# Relatório: o que do `deepseek-harness-docker` (sem S, Termux) se aplica ao `deepseek-harness-dockers` (com S, Docker / Pop!_OS)

Data: 2026-12-01. Branch de origem: `arena/46a8b9f3-deepseek-harness-dockers` (base `769fdea`).

Escopo: análise e plano. **Nenhum código foi alterado por este relatório.** Este documento é o único arquivo novo.

---

## 0. Premissas e método

**Premissa do usuário (confirmada):** o repositório sem S foi feito a partir de uma versão anterior do Docker. O versionamento dele está defasado (`0.2.3-alpha.2`). Por isso, nada de versão é portado. Todo pin que vier do sem S é substituído pelo valor do com S (`DSH_VERSION=0.2.3-alpha.3`, `IMAGE_VERSION=0.2.3-alpha.3-r1`).

**Fatos verificados neste ambiente:**

| Verificação | Resultado |
|---|---|
| Histórico | sem S = com S + `d72a1cf` (feature cdocker) + merge `7940976`. `769fdea` é ancestral do sem S (99 vs 97 commits). |
| `diff -rq` | 13 divergências, exatamente as do anexo. `compose.yaml`, `Dockerfile`, `Dockerfile.superagent`, `Dockerfile.market`, `Dockerfile.bwrap`, `smoke.sh`, `.env.example`, Helm `values.yaml` e `ci.yml` são idênticos. |
| Pacote oficial | `npm pack @deepseek-ai/dsh@0.2.3-alpha.3` baixou o tarball. Ele contém `lib/` e `src/`, mas a lógica do seletor de diretório fica em dependências separadas, que não vieram no tarball. |
| `make -n superagent-up superagent-down` | Gera `docker compose -p dsh-superagent ...`. Nome de projeto fixo. |
| `make -n superagent-logs` | Não existe no com S (existe no sem S). |
| `Dockerfile` (com S), linhas 321–335 | Já define `DISPLAY=:99`, `XDG_RUNTIME_DIR=/tmp/runtime-node`, `XDG_CACHE_HOME=/tmp/.cache` etc. |
| `README.en.md` (com S), ~linhas 116 e 324–329 | Documenta que o relay é o que permite publicação de porta Docker, e que o Super Agent pode coexistir com a instância 3080 usando `DSH_PORT=3082 DSH_DESKTOP_PORT=6082`. |
| `.github/workflows/ci.yml` (com S) | Roda `smoke.sh` na imagem base e no Super Agent, e `superagent-smoke.cjs`. |

**Não verificado (fica como pendência):**
- Comportamento de Docker em runtime: colisão de porta, prefixo de volume por projeto, consumo de RAM por instância. Não há Docker neste ambiente.
- Se o seletor de diretórios do Web UI abre em `/workspace` quando `HOME=/workspace`. O sem S afirma isso (`CDOCKER.md` §4). A lógica não está no tarball.

**Limitação de método:** reconferi no git, no diff, no Makefile, nos overlays, no relay e no pacote npm. As afirmações do anexo sobre tempo de build, RAM e comportamento em runtime são leitura, não medição.

---

## 1. Correções ao meu relatório anterior

Antes de qualquer proposta, corrijo três erros que eu tinha colocado na análise anterior:

1. **Eu recomendei cherry-pick do gate `DSH_WEB_RELAY_DISABLED` para o Pop!_OS. Está errado, e retiro.** O README do com S explica que o DSH escuta em `127.0.0.1:3080` dentro do container e que o relay encaminha a partir do IP do container. É isso que faz `127.0.0.1:3080:3080` funcionar em bridge. Com o gate ativo, a porta publicada não responde. O gate só faz sentido no chroot do Android, onde a rede é compartilhada com o host.
2. **Eu disse que o `.dockerignore` tinha bug. Não tem.** O `Dockerfile` do com S já faz `COPY scripts/dsh-container` e `COPY scripts/dsh-web-relay.cjs`, e o CI builda esse contexto na `main`. O padrão `*` só casa entradas da raiz.
3. **Eu disse que não havia runbook de multi-instância. Está parcialmente errado.** O README do com S já documenta a coexistência de um segundo Super Agent (`DSH_PORT=3082 DSH_DESKTOP_PORT=6082`). O que falta é parametrizar o nome do projeto no Makefile e um runbook consolidado.

---

## 2. Parte 1 — O que NÃO se aplica ao com S, e por quê

| # | Item do sem S | Por que não se aplica |
|---|---|---|
| 1 | `Dockerfile.cdocker` (4 estágios, ARM64, `--platform linux/arm64`) | Pop!_OS usa multi-arch amd64/arm64 com o `Dockerfile` atual. Um segundo Dockerfile duplicaria o build e o CI. |
| 2 | `Dockerfile.cdocker-superagent` | Depende de base `cdocker-full` e de pins de versão antigos. O com S já tem `Dockerfile.superagent` com base na imagem de mercado. |
| 3 | `compose.cdocker.yaml` e `compose.cdocker-superagent.yaml` | Overlays feitos para o chroot-distro. No Docker, o `compose.yaml` base já publica apenas em `127.0.0.1`. |
| 4 | Hunk 1 do entrypoint: links **incondicionais** | O com S usa `if [ -e … ]`, que é mais seguro. O sem S remove a guarda e cria symlinks para pacotes que podem não existir no `runtime-slim`. Trocar para incondicional é regressão. |
| 5 | Hunk 2 do entrypoint: defaults `DISPLAY` e `XDG_RUNTIME_DIR` | **Não é necessário.** O `Dockerfile` do com S já define essas variáveis via `ENV`. O hunk é no-op no Docker. |
| 6 | Hunk 3 do entrypoint: gate `DSH_WEB_RELAY_DISABLED` | **Prejudicial no Docker bridge.** Ver seção 1, item 1. Não há caso de uso no com S, porque `network_mode: host` é declarado não suportado no README. |
| 7 | `.dockerignore`: duas linhas novas | Sem bug a corrigir (ver seção 1, item 2). |
| 8 | `scripts/dsh-ssh-runtime` (sshd em loopback, chave pública) | No Docker, o host edita o workspace diretamente por bind mount (`DSH_SUPERAGENT_WORKSPACE=/caminho/do/host`). O SSH só se justifica no Android, onde não há bind comum do host. Além disso, a imagem do com S tem só `openssh-client`, não `openssh-server`. Adicionar sshd em um container com executores `danger-full-access` aumenta a superfície de ataque sem ganho claro. |
| 9 | `scripts/deepseek-harness-cdocker-superagent-entrypoint` | Só existe para encaixar o SSH. Sem SSH, não há o que encaixar. |
| 10 | `scripts/cdocker-smoke.sh` | Sobrepõe-se a `scripts/smoke.sh`, que já valida versão, pnpm, Node, glibc 2.41, contrato de runtime, configuração `127.0.0.1` e Web/noVNC/CDP. Os pontos únicos (node-pty, `/system` e `/data` vazios) são específicos do Android. |
| 11 | 13 alvos `cdocker-*` do Makefile | Substituídos pela parametrização proposta na seção 4 (menos alvos, mesma capacidade). |
| 12 | Pins `0.2.3-alpha.2` | Versão defasada. Nunca portar. |
| 13 | Variáveis `DSH_CDOCKER_*` no `.env.example` | Específicas do overlay cdocker. |
| 14 | Healthcheck e merge de `ports` do overlay (anexo §11.1) | Afetam o overlay cdocker. No com S não há overlay equivalente. O Super Agent herda um healthcheck que exige 6080 e 9222, o que é coerente, porque o Super Agent também roda o desktop. |
| 15 | `runtime-slim` (sem Chromium; redução de tamanho segundo o anexo, não medida) | Ideia útil para N instâncias, mas exige novo target de build, novo pipeline de publicação e nova matriz de CI. **Não justificado agora.** Ver seção 7, Reflexão 3. |
| 16 | `CDOCKER.md` (422 linhas, PT-BR) | Não copiar. Extrair apenas os conceitos de multi-projeto e multi-instância, reescritos para Docker (seção 4, item C). |

---

## 3. Parte 2 — O que se aplica: ganhos e perdas

| # | Proposta | Ganha em | Perde / custo | Veredito |
|---|---|---|---|---|
| A | Parametrizar o projeto do Super Agent: `SA_INSTANCE ?= dsh-superagent` usado por `superagent-up/down/pull/logs/ps` | Automação: N Super Agents sem comando manual. Padrão de nomes. Ponto único de mudança. | Nenhum no default (saída de `make -n` idêntica). Risco: `superagent-down` com nome errado não derruba o projeto certo. Mitigação: validação do nome. | **Aplicar** |
| B | Alvos `superagent-logs` e `superagent-ps` (parametrizados) | Usabilidade: hoje o usuário digita `docker compose -p ...`. | Mais alvos no Makefile. Mitigado porque os alvos substituem comandos longos. | **Aplicar**, junto com A |
| C | Parametrizar o projeto da instância base: `DSH_PROJECT ?=` opcional em `up/down/logs` | Dois clones do repositório com o mesmo nome de diretório não colidem mais. | Ganho pequeno. Default vazio mantém comportamento atual. | **Aplicar**, opcional, baixa prioridade |
| D | Runbook de multi-instância e multi-projeto em Docker (`docs/multi-instance.md`) | Usabilidade e onboarding. Consolida o que está espalhado no README. | Manutenção de mais um doc. Risco de divergência, se os comandos não forem testados. | **Aplicar**, com critério de aceite de comandos testados (seção 4.5) |
| E | Smoke manual de duas instâncias (`scripts/multi-instance-smoke.sh`, alvo `make multi-smoke`) | Automação de verificação de isolamento: portas, volumes e tokens distintos. | Consome muita RAM e tempo. Não deve entrar no `make verify` nem no CI padrão. | **Aplicar**, somente execução manual |
| F | Verificar o seletor de diretórios do Web UI (`HOME=/workspace` e subpastas) | Torna o item D confiável. | Exige ler dependências do DSH (fora do tarball). | **Aplicar** como pré-requisito do item D |
| G | SSH loopback no Super Agent | Edição remota pelo VS Code | Superfície de ataque, sshd na imagem, pouco ganho com bind mount. | **Rejeitar** |
| H | Target `runtime-slim` | RAM e disco por instância | Novo pipeline inteiro. | **Adiar**. Medir antes. |
| I | Gate do relay | Nada no Docker | Quebra publicação de porta | **Rejeitar** |

---

## 4. Plano de implementação (com S, `deepseek-harness-dockers`)

### 4.1 Itens e arquivos

**Item A + B — Super Agent parametrizado** (`Makefile`)

- Adicionar `SA_INSTANCE ?= dsh-superagent`.
- Definir uma variável única para o comando, por exemplo `SA_COMPOSE = docker compose -p $(SA_INSTANCE) -f compose.yaml -f compose.superagent.yaml`, e usá-la em `superagent-pull`, `superagent-up`, `superagent-down`, `superagent-logs`, `superagent-ps`.
- Validar `SA_INSTANCE` antes de usar: regex `^[a-z0-9][a-z0-9_-]*$`. Falhar com `$(error ...)` se não casar. Isso impede injeção de shell via nome do projeto.
- Adicionar `superagent-logs` e `superagent-ps` à linha `.PHONY` que já existe na linha 105 (não criar um quarto bloco `.PHONY`).
- Não alterar `build` nem `superagent-build`.

**Item C — projeto base opcional** (`Makefile`)

- `DSH_PROJECT ?=`. Em `up`, `down`, `logs`, usar `$(if $(DSH_PROJECT),-p $(DSH_PROJECT))`.
- Default vazio: comportamento idêntico ao atual.

**Item D — runbook** (`docs/multi-instance.md`, novo; link a partir de `README.en.md`)

Conteúdo mínimo:
1. Uma instância, vários projetos: `DSH_WORKSPACE` apontando para uma pasta-pai, **somente após a verificação do item F**.
2. Projeto único, confinado: `DSH_WORKSPACE` apontando para o repositório.
3. N instâncias base: `DSH_PROJECT`, `DSH_PORT`, `DSH_WORKSPACE`, todos distintos.
4. N Super Agents: `SA_INSTANCE`, `DSH_PORT`, `DSH_DESKTOP_PORT`, `DSH_SUPERAGENT_WORKSPACE`, todos distintos.
5. Volumes: nomes prefixados por projeto. Como verificar com `docker volume ls`.
6. Portas: todas em `127.0.0.1`. Erro típico `port is already allocated`.
7. Guardrails: nunca montar `$HOME` inteiro. Não compartilhar workspace entre dois Super Agents. Super Agent usa `danger-full-access` dentro do container.
8. Backup e limpeza: `down` preserva volumes; `down -v` apaga.
9. Recursos: não citar números de RAM sem medição. Pedir ao usuário que meça.

**Item E — smoke manual** (`scripts/multi-instance-smoke.sh`, novo; alvo `multi-smoke`)

- Sobe duas instâncias base com projetos, portas e workspaces distintos (portas livres escolhidas com o mesmo método de `superagent-smoke.cjs`).
- Verifica: `GET /` sem token retorna 401 nas duas; tokens do log são distintos; volumes `dsh-home` são distintos por projeto.
- Limpeza garantida com `trap`, removendo containers e volumes criados pelo próprio teste.
- Não é chamado por `verify`. Não é adicionado ao CI.

### 4.2 Requisitos

- Pop!_OS 24 com Docker Engine e plugin Compose v2.
- `make`, `bash`, `curl`.
- Imagens disponíveis: `make pull` ou build local.
- Portas livres: 3080, 3082, 6080, 6082 (ou as escolhidas).
- Memória livre suficiente para duas instâncias com Chromium. **Medir** antes de definir um mínimo.

### 4.3 Restrições

- Não alterar `Dockerfile`, `Dockerfile.superagent`, `compose.yaml` base nem o `.env.example` nos defaults.
- Não alterar nenhum literal de versão. Se algum doc citar versão, usar variável ou o valor atual do Makefile, nunca um valor fixo novo.
- Não adicionar SSH, `dsh-ssh-runtime`, `cdocker-*` ou o gate do relay.
- Todas as portas publicadas em `127.0.0.1`.
- `make verify` precisa continuar verde. Em particular, `check-version-consistency.sh` não pode quebrar com as mudanças no Makefile e no README.
- Trabalhar apenas no branch atual. Sem novo branch.

### 4.4 Como fazer (ordem)

1. Ler `scripts/check-version-consistency.sh` e confirmar quais literais do `README.en.md` ele exige. Não remover esses trechos.
2. Fazer a **linha de base**: salvar `make -n` de todos os alvos afetados (`superagent-*`, `up`, `down`, `logs`) em um arquivo. Esse arquivo é a referência de "comportamento default inalterado".
3. Implementar A e B. Rodar `make -n` de novo e comparar com a linha de base: deve ser idêntico com defaults.
4. Implementar C. Repetir a comparação.
5. Executar a verificação do item F (ler o código das dependências do DSH, ou testar no `multi-smoke` manual). Só depois escrever o trecho sobre multi-projeto no item D.
6. Escrever `docs/multi-instance.md` e o link em `README.en.md`.
7. Implementar E. Não ligar em `verify`.
8. `make verify`.
9. Teste manual em Pop!_OS 24 com Docker: `make multi-smoke`, e cada comando do runbook copiado e colado.
10. Commit e push no branch atual. Um commit por item (A+B, C, D, E) facilita a reversão.

### 4.5 Critérios de aceite

| Critério | Como medir |
|---|---|
| Default inalterado | `make -n` dos alvos afetados é idêntico à linha de base |
| Parametrização funciona | `make -n superagent-up SA_INSTANCE=sa2` contém `-p sa2` |
| Nome inválido é rejeitado | `make -n superagent-up SA_INSTANCE='x;y'` falha com erro |
| `make verify` verde | comando passa |
| Duas instâncias base isoladas | `make multi-smoke` passa em Pop!_OS 24 |
| Dois Super Agents coexistem | `DSH_PORT=3082 DSH_DESKTOP_PORT=6082 SA_INSTANCE=sa2 make superagent-up` sobe junto com a instância base |
| Comandos do runbook testados | cada bloco de comando do `docs/multi-instance.md` executado uma vez |
| Nenhum literal de versão novo | `git diff` não contém string nova de versão |
| Reversível | `git revert` de cada commit deixa o repo no estado anterior |

### 4.6 Rollback

Cada item é um commit separado. Reverter o commit do item afetado. Nenhuma imagem é publicada por este plano, então não há artefato externo a limpar.

---

## 5. Reflexão 1 — Engenheiro(a) de desenvolvimento

A pergunta de engenharia é: **qual é o menor conjunto de mudanças que resolve a necessidade de multi-projeto e multi-Super Agent, sem criar um segundo caminho de build?**

- O com S já tem 80% da capacidade: `DSH_WORKSPACE`, `DSH_PORT`, `DSH_DESKTOP_PORT`, `DSH_SUPERAGENT_WORKSPACE`, `-p dsh-superagent` e volumes nomeados.
- A lacuna está em três lugares: o nome do projeto do Super Agent é fixo no Makefile; não há alvos de logs e status para ele; e não há runbook consolidado.
- O sem S resolve isso com um **alvo por operação** e **um arquivo de overlay por variante**. A versão do com S resolve com **uma variável** e **zero overlays novos**. A segunda é mais simples de manter.
- Portanto, o plano aplica o padrão do sem S (nomes de instância explícitos, runbook, smoke de isolamento) e rejeita a estrutura (overlays, Dockerfiles, 13 alvos).
- Ponto de cuidado: `make -n` é a ferramenta de regressão certa para Makefile, porque não executa Docker e mostra exatamente o comando.

Conclusão da reflexão 1: **A, B, C, D, E e F**, com a ordem da seção 4.4.

---

## 6. Reflexão 2 — Revisor(a) hostil

Ataques ao plano, um por um:

1. **"Você não testou nenhum comando Docker. O runbook é ficção."**
   Verdade para este ambiente. Por isso o critério de aceite exige execução manual de cada bloco no Pop!_OS 24, e o plano não pode ser dado como concluído sem isso. Se não for possível testar, o runbook não sai do estado de rascunho.

2. **"Parametrizar `-p` abre porta para `superagent-down` derrubar a instância errada."**
   Mitigação: validação do nome e default idêntico ao atual. Com o nome explícito, o operador escolhe conscientemente. Ainda assim, a documentação deve mostrar `make superagent-ps` antes de `down`.

3. **"Dois Super Agents no mesmo workspace é um risco real. Os dois executores em `danger-full-access` vão brigar pelo mesmo git."**
   Concordo. Não há como o Makefile detectar isso entre instâncias sem estado global. A resposta é documentação com aviso explícito e exemplo de workspaces distintos. Registro como risco residual aceito, não resolvido.

4. **"Multi-projeto via `DSH_WORKSPACE` em pasta-pai depende de comportamento do seletor que você não verificou."**
   Correto. Por isso o item F é pré-requisito do item D. Se o seletor não abrir em `/workspace`, o runbook deve descrever só o modo de projeto único, e o multi-projeto vira instância separada.

5. **"O smoke de duas instâncias vai estourar a RAM do Pop!_OS e travar a máquina."**
   Possível. Por isso é só manual, fora de `verify` e de CI, e o runbook deve pedir medição antes de subir mais de uma instância. Não deve haver número de RAM sem medição.

6. **"`DSH_PROJECT` no `up` vai fazer alguém rodar `make down` e não derrubar nada."**
   Possível. Mitigação: o default é vazio, então `make down` sem a variável continua usando o nome padrão, como hoje. A doc deve dizer que o `down` precisa do mesmo `DSH_PROJECT` do `up`.

7. **"Você está adicionando complexidade para um caso de uso que a maioria não tem."**
   Parcialmente. Por isso o item C (projeto base) é opcional e de baixa prioridade. Os itens A, B, D, E e F são a parte com ganho real.

8. **"Por que não portar o `runtime-slim`? Multi-instância sem slim é caro."**
   Argumento válido. Mas o slim exige novo target, novo job de CI, nova publicação e novo tag, e o ganho não foi medido no com S. Sem medição, é uma aposta. Vira item de avaliação, não de implementação.

9. **"O que garante que o SSH do sem S não volta por outro caminho?"**
   Nada no código. Está na restrição de não adicionar sshd. Revisão de PR deve checar `openssh-server` no `Dockerfile.superagent`.

10. **"A tabela de 'não se aplica' afirma que o hunk 2 é no-op. Foi verificado?"**
    Foi verificado por leitura: o `Dockerfile` do com S define `DISPLAY` e `XDG_RUNTIME_DIR` em `ENV` (linhas 327 e 328). O entrypoint, portanto, recebe os valores pelo ambiente. Não foi testado em runtime, mas a leitura é direta.

Conclusão da reflexão 2: o plano sobrevive, com três mudanças: (a) a verificação do seletor vira pré-requisito explícito; (b) o smoke fica fora de CI e de `verify`; (c) o runbook só sai do rascunho após execução manual.

---

## 7. Reflexão 3 — Conclusão garantista

Combinando as duas reflexões:

**Aplicar, nesta ordem:**
1. **A + B** — Super Agent parametrizado com `SA_INSTANCE`, validação de nome, alvos `logs` e `ps`. Maior ganho, menor risco, verificável com `make -n`.
2. **F** — verificação do seletor de diretórios. Sem isso, o multi-projeto não pode ser documentado como fato.
3. **D** — runbook em `docs/multi-instance.md`, com cada bloco testado.
4. **E** — smoke manual de duas instâncias base.
5. **C** — `DSH_PROJECT` opcional. Por último, por ter o menor ganho.

**Não aplicar:**
- SSH loopback (G): risco maior que o ganho no Docker, porque o bind mount já dá acesso direto ao workspace.
- Gate do relay (I): quebra a publicação de porta.
- `runtime-slim` (H): medir antes. Se a medição mostrar que N instâncias não cabem na máquina, reabrir como item separado.
- Overlays, Dockerfiles e alvos `cdocker-*` do sem S: duplicam o build e o CI.
- Qualquer versão do sem S.

**O que otimizar, já no plano:**
- Um único comando parametrizado (`SA_COMPOSE`) em vez de repetir `docker compose -p ...` em cinco alvos.
- Um único lugar de validação de nome de instância.
- Uma única fonte de versão, que já é o `Makefile`. Não criar mais literais.
- Uma linha de base de `make -n` para provar que o default não mudou.

**O que fica explicitamente em aberto (risco residual aceito):**
- Dois Super Agents no mesmo workspace: só documentação.
- Consumo de RAM por instância: só medição.
- Comportamento do seletor de diretórios: só verificação.

---

## 8. Resumo executivo

- Os dois repositórios são o mesmo projeto em momentos diferentes. O sem S acrescenta uma trilha Android, e não há nada de Pop!_OS exclusivo no com S.
- O que o Pop!_OS precisa do sem S é a **organização** (nomes de instância explícitos, runbook, isolamento verificado), não a **infraestrutura** (overlays, SSH, ARM64, chroot).
- Dois conselhos da auditoria anterior estavam errados e foram retirados: cherry-pick do gate do relay e o suposto bug do `.dockerignore`.
- Plano: A+B, F, D, E, C, nessa ordem, com critérios de aceite mensuráveis e rollback por commit.
