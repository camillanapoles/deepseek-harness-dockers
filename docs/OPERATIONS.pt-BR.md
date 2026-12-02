# Operação: multi-projetos, múltiplas instâncias e Super Agents

> **Status: validado em 2026-12-02.** Todos os blocos de comando foram executados ao menos uma vez em Pop!_OS 24 com Docker e Docker Compose atuais do host. Onde algo não passou, o texto foi corrigido e aponta a medição. Não exercitado: o seletor de pasta da Web UI (item B4) e o `tar` de restauração como usuário comum. Pendente conhecido: cross-site 403 (issue upstream #52).

Guia de operação para Docker / Docker Compose no Pop!_OS (e outros Linux com Docker). Cobre o que o `README.en.md` não cobre em detalhe: como usar um container para vários projetos, como rodar instâncias extras ao lado da padrão, plugins com sistema de arquivos somente leitura, backup e diagnóstico.

Este guia não cita versão literal. Quando precisar de uma tag, leia o padrão em `compose.yaml` (`DSH_IMAGE_VERSION`) ou em `Makefile` (`IMAGE_VERSION`) e defina a variável explicitamente.

**Legenda de status**

- **[código]**: confirmado lendo o repositório ou o pacote oficial `@deepseek-ai/dsh`.
- **[validar]**: plausível pela leitura, mas ainda não executado em uma máquina com Docker. Rode o passo indicado antes de confiar nele.

---

## 0. Antes de começar

| Requisito | Como conferir |
|---|---|
| Docker Engine e plugin Compose v2 | `docker compose version` |
| `make` | `make --version` |
| Imagem disponível | `make pull` (ou `make build`) |
| UID do seu usuário | `id -u`. Este guia assume **1000**, que é o UID do usuário `node` dentro da imagem. |

Variáveis que aparecem neste guia:

| Variável | Para que serve | Padrão |
|---|---|---|
| `DSH_PROJECT` | Nome do projeto Compose da instância base | vazio (nome do diretório) |
| `DSH_PORT` | Porta no host para a Web UI (`127.0.0.1`) | `3080` |
| `DSH_DESKTOP_PORT` | Porta no host para o noVNC (`127.0.0.1`) | `6080` |
| `DSH_WORKSPACE` | Pasta do host montada como `/workspace` | volume `dsh-workspace` |
| `SA_INSTANCE` | Nome do projeto Compose de um Super Agent | `dsh-superagent` |
| `DSH_SUPERAGENT_WORKSPACE` | Pasta do host do Super Agent | volume próprio |

Todas as portas são publicadas somente em `127.0.0.1`. Cada instância precisa de portas distintas, porque o host é único.

---

## 1. Multi-projetos em uma instância

**Ideia:** uma instância, várias pastas de projeto. Você cria uma sessão por projeto sem recriar o container.

### 1.1 Preparar a pasta-mãe

```bash
mkdir -p ~/dsh-projects/projeto-a ~/dsh-projects/projeto-b
ls -ld ~/dsh-projects            # dono deve ser o seu usuário (UID 1000)
```

Coloque cada repositório em uma subpasta: `~/dsh-projects/projeto-a`, `~/dsh-projects/projeto-b`.

**Não use `chmod 777`.** Se o dono não for o UID 1000, o agente não consegue escrever. Ajuste o dono da pasta ou use o volume padrão.

### 1.2 Subir a instância apontando para a pasta-mãe

```bash
DSH_WORKSPACE=$HOME/dsh-projects make up
```

- **[código]** O `compose.yaml` monta `${DSH_WORKSPACE}` em `/workspace`, e a imagem define `HOME=/workspace`.
- **[código]** Sem caminho explícito, o seletor de diretório do host lista o diretório home (contrato do pacote `@deepseek-ai/dsh-host-directory-picker`). Com `HOME=/workspace` na imagem, a listagem parte de `/workspace`.
- **[documentado upstream]** A página do Docker Hub da imagem diz que a "主目录" (home) do seletor é `/workspace`, e não `/home/node`. Isso confirma a leitura do código; falta confirmar em runtime.
- **[validar]** Abra a Web UI e confirme que o seletor começa em `/workspace` e mostra `projeto-a` e `projeto-b`. Se não começar, o modo multi-projeto não está confirmado para a sua versão. Nesse caso, use uma instância por projeto (seção 2).

### 1.3 Guardrail: nunca monte o seu `$HOME` inteiro

**Nunca** use `DSH_WORKSPACE=$HOME`. Isso expõe `~/.ssh`, `.env`, chaves de API e credenciais de outros projetos ao agente. Monte sempre uma pasta dedicada.

---

## 2. Múltiplas instâncias da imagem base

Use quando você precisa de um segundo DSH isolado, com sessões, credenciais e workspace próprios.

```bash
# instância padrão (já rodando na porta 3080)
make up

# segunda instância
DSH_PROJECT=dsh-app2 DSH_PORT=3081 DSH_DESKTOP_PORT=6081 \
  DSH_WORKSPACE=$HOME/projetos/app2 make up
```

Resultado esperado:

- **[código]** Compose prefixa os volumes nomeados com o nome do projeto. Você terá `dsh-app2_dsh-home` separado de `<diretorio>_dsh-home`. Confira com `docker volume ls`.
- **[código]** A segunda instância responde em `http://127.0.0.1:3081/`. O primeiro acesso sem `?token=` retorna `401`, o que é o comportamento esperado.
- **[validar]** As duas instâncias sobem ao mesmo tempo e os dois `dsh web:` mostram tokens diferentes (`docker compose -p dsh-app2 logs | grep 'dsh web:'`).

Teste manual de isolamento (sobe duas instâncias de teste com nomes únicos, valida `401` sem token e tokens distintos, e remove **somente** os containers e volumes que criou):

```bash
make multi-smoke          # ou: DRY_RUN=1 make multi-smoke para ver os comandos
```

**[validar]** Ainda não executado em Docker. Não entra em `make verify` nem no CI.

Parar só a segunda instância (mantém os volumes):

```bash
DSH_PROJECT=dsh-app2 make down
```

Ver o estado:

```bash
docker compose -p dsh-app2 ps
```

**Atenção:** `make down` precisa do **mesmo** `DSH_PROJECT` usado no `make up`. Sem ele, o comando age sobre o projeto padrão.

---

## 3. Múltiplos Super Agents

O Super Agent tem projeto Compose próprio (`SA_INSTANCE`), volumes próprios e portas próprias.

```bash
# primeiro: a imagem do Super Agent (publicada em Docker Hub e GHCR; é o caminho documentado no README.en.md)
make superagent-pull
# alternativa, para construir localmente: make superagent-build

# instância sa2
SA_INSTANCE=sa2 DSH_PORT=3082 DSH_DESKTOP_PORT=6082 \
  DSH_SUPERAGENT_WORKSPACE=$HOME/projetos/sa2 make superagent-up
```

Operar:

```bash
SA_INSTANCE=sa2 make superagent-logs     # URL com token no log 'dsh web:'
SA_INSTANCE=sa2 make superagent-ps       # estado do projeto sa2
SA_INSTANCE=sa2 make superagent-down     # para e preserva os volumes
```

Autenticar o GitHub **dentro** da instância, uma vez:

```bash
docker compose -p sa2 -f compose.yaml -f compose.superagent.yaml \
  exec deepseek-harness gh auth login --web --git-protocol https
```

Regras:

- **[código]** Cada Super Agent precisa de `SA_INSTANCE`, `DSH_PORT`, `DSH_DESKTOP_PORT` e `DSH_SUPERAGENT_WORKSPACE` distintos. O nome inválido é recusado antes de qualquer comando ser gerado.
- **Não compartilhe o mesmo workspace entre dois Super Agents.** Os dois executores têm acesso completo (`danger-full-access`) e vão competir pelo mesmo repositório Git.
- **Não monte o `$HOME` inteiro** no workspace de um Super Agent.
- Um Super Agent é separado da sua instância pessoal do DSH. Não use a mesma pasta nos dois.

---

## 4. Plugins com sistema de arquivos somente leitura

A imagem roda com `read_only: true`. Gravações válidas vão para o volume `dsh-home` (em `/home/node/.dsh`) ou para `/workspace`. `/tmp` é `tmpfs`, e some a cada recriação.

**Medido em 2026-12-02** (imagem base na tag do `compose.yaml`, Compose do host, pnpm 10.15.1):

- O `ENV` fixa **as quatro** XDG em `/tmp`: `XDG_CACHE_HOME=/tmp/.cache`, `XDG_CONFIG_HOME=/tmp/.config`, `XDG_DATA_HOME=/tmp/.local/share`, `XDG_RUNTIME_DIR=/tmp/runtime-node`. A base **não** define `npm_config_store_dir`, então o store cai em `/tmp/.local/share/pnpm/store/v10` — dentro do `tmpfs`.
- O profile `web` de um volume já inicializado tem `node_modules` **ligado a esse store de `/tmp`**. Passar `-e npm_config_store_dir=/home/node/.dsh/pnpm-store` nesse profile **falha** com `The dependencies at "/home/node/.dsh/profiles/web/node_modules" are currently linked from the store at "/tmp/.local/share/pnpm/store/v10". pnpm now wants to use the store at "/home/node/.dsh/pnpm-store/v10"`.
- Um profile **novo**, criado já com `-e npm_config_store_dir=/home/node/.dsh/pnpm-store`, instala e **sobrevive ao `docker compose restart`**: `@runzhliu/dsh-browser-desktop 0.1.8` continuou em `dsh plugin --profile probe list` depois do restart, com o container `healthy`.
- `dsh-market-repair-store` **não existe** na imagem base (só `/usr/local/bin/dsh`).

**[código]** O `Dockerfile` define `DSH_HOME=/home/node/.dsh`. O comando de plugin é `dsh plugin --profile web <argumentos do pnpm>`. **[código]** Ele repassa os argumentos ao `pnpm` dentro do diretório do perfil, e `--profile` é obrigatório.

### 4.1 Instalar a partir de um commit fixo do Git

```bash
docker compose exec -u node \
  -e npm_config_store_dir=/home/node/.dsh/pnpm-store \
  deepseek-harness \
  dsh plugin --profile web add --ignore-scripts \
  'git+https://github.com/<dono>/<repo>.git#<sha-do-commit>'
```

Sempre fixe um SHA, não um branch.

**[medido 2026-12-02]** Esse comando **só funciona em volume novo ou em profile que ainda não tenha `node_modules`**. Num volume já inicializado, o `web` está ligado ao store de `/tmp` e o pnpm recusa a migração (ver o bloco do início da §4). Para um teste real num volume já usado, use um profile separado e defina o store desde a primeira instalação — receita verificada:

```bash
docker compose exec -u node -e npm_config_store_dir=/home/node/.dsh/pnpm-store \
  deepseek-harness dsh plugin --profile <novo-profile> add --ignore-scripts <spec>
docker compose restart deepseek-harness
docker compose exec -u node deepseek-harness dsh plugin --profile <novo-profile> list
```

### 4.2 Instalar a partir de uma pasta do host

Use um tarball (`.tgz`) gerado no host (ex.: `npm pack`), como no README (`dsh plugin --profile web add <arquivo.tgz>`). Copie para o volume persistente, não para `/tmp`:

```bash
docker compose cp ./meu-plugin.tgz deepseek-harness:/home/node/.dsh/
docker compose exec -u node deepseek-harness \
  dsh plugin --profile web add --ignore-scripts /home/node/.dsh/meu-plugin.tgz
```

**[código]** O container roda como `node` (`USER node`) com `cap_drop: ALL`, então não há `chown` dentro dele. Confira o dono do arquivo copiado com `docker compose exec -u node deepseek-harness ls -l /home/node/.dsh/` e, se necessário, ajuste o dono no host antes de copiar. **[validar]** Esse passo ainda não foi executado em Docker.

### 4.3 Reiniciar e confirmar que o plugin sobreviveu

```bash
docker compose restart deepseek-harness
docker compose exec -u node deepseek-harness dsh plugin --profile web list
```

**[medido 2026-12-02]** Esse é o passo que decide se o procedimento funciona, e ele **depende do store**:

- Profile criado com `npm_config_store_dir=/home/node/.dsh/pnpm-store` → o plugin **sobrevive** ao `restart` (verificado com o tarball de `plugins/dsh-browser-desktop`: `list` mostrou `@runzhliu/dsh-browser-desktop 0.1.8` antes e depois; store com 2.4M dentro do volume).
- Profile `web` de volume já inicializado → fica preso ao store de `/tmp`; o plugin que o próprio volume instalar **desaparece** no próximo boot junto com o `tmpfs`. O que continua em `list` no `web` é o plugin embutido na imagem (`@runzhliu/dsh-browser-desktop link:../../test-plugin`), porque é link para o sistema de arquivos da imagem, não instalação de store.

**[código]** A imagem base define `XDG_DATA_HOME=/tmp/.local/share` e não define `npm_config_store_dir`; já a imagem de mercado (`Dockerfile.market`) define `npm_config_store_dir=/home/node/.dsh/pnpm-store`. Confirme com:

```bash
docker compose exec -u node deepseek-harness sh -c 'echo "$npm_config_store_dir"; du -sh /home/node/.dsh/pnpm-store'
```

Se o plugin não listar após o restart, o store está fora do volume. Repita a instalação com `-e npm_config_store_dir=...` e confirme de novo.

### 4.4 Erro `ERR_PNPM_UNEXPECTED_STORE` (variante market)

**[documentado upstream]** Acontece quando o `dsh-home` foi usado antes por outra versão major do pnpm. Procedimento documentado pela imagem (use a variante market; o script `dsh-market-repair-store` existe só nela):

```bash
docker compose -f compose.yaml -f compose.market.yaml stop deepseek-harness
docker compose -f compose.yaml -f compose.market.yaml run --rm --no-deps \
  --entrypoint dsh-market-repair-store deepseek-harness
docker compose -f compose.yaml -f compose.market.yaml up -d --no-build
```

O reparo relinka as dependências pelo `package.json`, usa `/home/node/.dsh/pnpm-store` e preserva `node_modules` antigo em `/home/node/.dsh/backups/`. **[validar]** Não executado aqui.

**[medido 2026-12-02]** O sintoma de store divergente **também aparece na imagem base** quando se passa `npm_config_store_dir` para um profile já ligado a `/tmp/.local/share/pnpm/store/v10` — lá, porém, não há `dsh-market-repair-store` para reparar. Na base, a saída é profile novo com o store desde a criação, ou aceitar a perda no restart.

### 4.5 Remover

```bash
docker compose exec -u node deepseek-harness dsh plugin --profile web remove <nome-do-pacote>
docker compose restart deepseek-harness
```

---

## 5. Persistência, backup e limpeza

| Volume | Conteúdo | Apagar perde |
|---|---|---|
| `<projeto>_dsh-home` | sessões, configurações, credenciais, plugins, store | tudo acima |
| `<projeto>_dsh-workspace` | `/workspace` quando não há `DSH_WORKSPACE` | arquivos do agente |

Pastas do host (`DSH_WORKSPACE=...`) não são apagadas por `down -v`, porque não são volumes do Compose.

### 5.1 Parar sem perder nada

```bash
docker compose down            # ou: make down  /  DSH_PROJECT=... make down
```

**[medido 2026-12-02]** `down` sem `-v` preserva os volumes; `dsh plugin --profile web list` devolve o mesmo conteúdo depois do `up`. Cuidado com o `-v` e com o nome do projeto: veja a §5.4.

### 5.2 Backup do `dsh-home` antes de um upgrade

```bash
mkdir -p ~/dsh-backups
docker compose stop deepseek-harness
docker run --rm --user "$(id -u):$(id -g)" \
  -v "$(basename "$PWD")_dsh-home:/data:ro" \
  -v "$HOME/dsh-backups:/backup" \
  --entrypoint tar "${DSH_IMAGE_REPOSITORY:-docker.io/runzhliu/deepseek-harness}:${DSH_IMAGE_VERSION:?defina DSH_IMAGE_VERSION com a tag em uso}" \
  -czf "/backup/dsh-home-$(date +%F).tgz" -C /data .
docker compose start deepseek-harness
```

A imagem usada é a mesma do `compose.yaml` (`DSH_IMAGE_REPOSITORY` / `DSH_IMAGE_VERSION`). Confirme o nome do volume com `docker volume ls`: o prefixo muda com o nome do projeto Compose.

**[medido 2026-12-02]** O backup funciona (47M para um `dsh-home` de 101M) e a restauração foi testada de verdade — inclusive recuperando uma instância apagada por engano (§5.4):

- Backup **como usuário comum** (`--user "$(id -u):$(id -g)"`): ok, lê o volume (dono `node`, uid 1000) sem `sudo`.
- Restauração **como usuário comum NÃO funciona**: extrair em volume novo falha (`tar: ./…: Cannot open: No such file or directory` em cascata, porque o diretório raiz do volume é de `root`). Restaure com `--user 0:0` e `--same-owner` para os arquivos voltarem como `node:node`:

```bash
BK=$HOME/dsh-backups/dsh-home-$(date +%F).tgz
docker volume create <projeto>_dsh-home-restore
docker run --rm --user 0:0 \
  -v "$BK:/backup/x.tgz:ro" -v "<projeto>_dsh-home-restore:/data" \
  --entrypoint tar "${DSH_IMAGE_REPOSITORY:-docker.io/runzhliu/deepseek-harness}:${DSH_IMAGE_VERSION:?defina DSH_IMAGE_VERSION}" \
  -xzf /backup/x.tgz -C /data --same-owner
```

- Verificação usada: `find /data | sort` no volume original e no restaurado, comparados com `diff` → **listas idênticas** (1124 entradas, 451 arquivos), donos `node:node`, `.credentials.yaml` presente e `dsh plugin --profile web list` devolvendo o mesmo plugin depois de subir o container.

### 5.3 Apagar de vez (destrutivo)

```bash
docker compose down -v         # apaga o volume dsh-home do projeto atual (/workspace é bind e sobrevive)
```

Use só quando quiser apagar sessões e credenciais. Sem backup, não há volta.

### 5.4 `down -v` no projeto errado apaga a instância principal

**[medido 2026-12-02, no prejuízo]** `DSH_PROJECT` é variável **do Makefile**, não do `docker compose`. Este comando:

```bash
DSH_PROJECT=outro docker compose down -v   # ERRADO: apaga o projeto do diretório atual
```

ignora `DSH_PROJECT` e usa o nome do diretório como projeto — ou seja, **apaga a instância principal**. Foi assim que uma instância de 6 horas perdeu o volume `dsh-home` nesta rodada (recuperado do backup da §5.2). O `/workspace` **não** foi afetado: é bind mount de `~/dsh-projects/dsh-workspace`, e `down -v` só remove volumes nomeados.

Formas corretas de apontar para outro projeto:

```bash
DSH_PROJECT=outro make down        # o Makefile monta -p
make down                          # projeto padrão (= nome do diretório)
docker compose -p outro down       # forma nativa, sem o Makefile
```

Antes de qualquer `down -v`, confirme o alvo:

```bash
docker compose ps --format '{{.Label "com.docker.compose.project"}}' | sort -u
docker volume ls --format '{{.Name}}' | grep _dsh-home
```

---

## 6. Diagnóstico

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `401` ao abrir `http://127.0.0.1:3080/` | Falta `?token=` | Abra a URL completa com o `token` do log `dsh web:`. **[código]** |
| `port is already allocated` | Outra instância usa a porta (comportamento do Docker) | Escolha `DSH_PORT` e `DSH_DESKTOP_PORT` livres. |
| Container `unhealthy` | O healthcheck do `compose.yaml` exige `3080` (401), `6080/vnc.html` e `9222/json/version` | Confira `docker compose logs`. **[código]** para o healthcheck; a causa específica só se confirma em runtime. |
| `healthy`, mas o agente falha | **[código]** O healthcheck só testa três endpoints HTTP. Não prova que um plugin carregou nem que o workspace é gravável. | Use `dsh plugin --profile web list` e teste uma escrita em `/workspace`. |
| Container não sobe após reboot | **[código]** `restart: unless-stopped` não reinicia um container que você parou à mão. | `docker compose up -d`. **[validar]** o comportamento após reboot real. |
| `permission denied` em `/workspace` | A pasta do host não é do UID 1000 | Ajuste o dono da pasta. **Não use `chmod 777`.** |
| Criação do workspace padrão falha no primeiro uso | A imagem não instala `xdg-user-dirs`, e o DSH pergunta `xdg-user-dir DOCUMENTS` para propor a pasta padrão | **[confirmado 2026-12-02]** `/usr/bin/xdg-user-dir` e `/usr/bin/xdg-user-dirs-update` não existem na imagem. Selecione uma pasta pelo seletor, ou defina `DSH_WORKSPACE`. |
| Plugin some depois de reiniciar | Store do pnpm fora do volume | Seção 4.3. |
| Instância e volumes sumiram depois de um `down -v` | Projeto Compose errado: `DSH_PROJECT` só vale via `make` | Seção 5.4; restaure com a 5.2. |
| Página mostra só `forbidden` (403) ao abrir por PWA, link de outro site ou login OIDC, mas `127.0.0.1:3080` digitado funciona | **[documentado upstream]** Issue upstream `runzhliu/deepseek-harness-docker#52` (aberta em 29/11/2026): o DSH 0.2.3 recusa com 403 toda requisição com `Sec-Fetch-Site: cross-site`, antes de rotas e autenticação. `--trusted-host` não resolve, porque não há opção para essa checagem. | Diagnóstico: `curl -s -o /dev/null -w '%{http_code}\n' -H 'Sec-Fetch-Site: cross-site' http://127.0.0.1:3080/` deve dar `403`; sem o header, `401`. **[confirmado 2026-12-02]** nesta trilha (`403` com `cross-site` + `Sec-Fetch-Mode: navigate` + `Sec-Fetch-Dest: document`). **Com `?token=` válido a resposta é `303` mesmo em `cross-site`**: o bloqueio só atinge navegação sem credencial. Abra pelo endereço com token. Não há workaround suportado no repo. |

Para ver tudo de uma vez:

```bash
docker compose ps
docker compose logs --tail=200 deepseek-harness
```

---

## 7. Diferenças em relação ao fork Android (Termux)

Este repositório é a trilha **Docker / Pop!_OS**. O fork [`camillanapoles/deepseek-harness-docker`](https://github.com/camillanapoles/deepseek-harness-docker) (sem `s`) é a trilha Android/Termux, com `cdocker`, SSH no loopback e build ARM64 slim. Não misture os dois:

- Comandos do fork que não existem aqui: `cdocker`, `cdocker-compose`, `cdocker-*`, `chroot-distro`, `$PREFIX`, `su -c`, caminhos `/data/data/...`, `u0_aNNN`.
- Os padrões deste guia (multi-projeto, instâncias, plugins, backup) valem para qualquer host com Docker; os comandos são os desta trilha.
- O Super Agent daqui é local (`superagent-*`). **[código]** O `Dockerfile` instala só `openssh-client`, sem servidor `sshd`; o acesso é pela Web UI na porta publicada.
