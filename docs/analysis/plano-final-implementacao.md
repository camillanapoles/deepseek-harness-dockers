# Plano final de implementação (trilha Docker / Pop!_OS)

Consolidação do plano `auditoria-…(2).md` (§15–21), validado contra o repositório e o pacote oficial `@deepseek-ai/dsh@0.2.3-alpha.3`. Branch: `arena/46a8b9f3-deepseek-harness-dockers`, base `769fdeac`.

**Escopo:** multi-projetos e super-agentes em Docker no Pop!_OS 24. Não é Termux, Android nem `cdocker`. Não se portam pins `alpha.2` do sem S.

**Honestidade de execução:** a redação original deste plano foi feita em ambiente sem Docker, `helm` nem `shellcheck`; tudo que dependia de build, runtime ou render foi escrito e não executado. **Atualização 2026-12-02:** a §11 registra a execução no Pop!_OS 24 (Docker 29.10.1, Compose v5.8.1, helm 3.x). Onde a §11 contradiz as tabelas das §2, §3.1 e §10, **vale a §11**.

---

## 1. O que foi validado no anexo (2) e o que mudou

O anexo estava majoritariamente certo na análise de risco, mas tinha afirmações erradas que foram corrigidas antes de qualquer implementação.

| Afirmação do anexo | Veredito | Evidência |
|---|---|---|
| `HOME=/home/node` causa a falha de plugin em `read_only` | **Errada.** A imagem define `HOME=/workspace`. O risco real é `XDG_*` apontando para `/tmp` (`tmpfs`, some no restart). | `Dockerfile` (bloco `ENV`) |
| `!scripts/` está na linha 8 do `.dockerignore` | **Errada na linha.** Está na linha 7. O conteúdo está certo: não há bug de re-inclusão. | leitura do arquivo com numeração |
| `install_profile_package_link` quebra o build (crash) | **Errada.** O script não usa `set -e`. A guarda serve para evitar link pendurado, não crash. | leitura de `scripts/deepseek-harness-entrypoint` |
| Makefile: `SA_INSTANCE` e validação de nome | **Correta**, com ressalvas de implementação (seção 4, F3). | testes G10/G11 |
| Plugin sob `read_only` é o que mais dói | **Correta como risco.** Hipótese ainda não testada. | depende de Docker |

**Regra adotada:** antes de afirmar que um arquivo está errado, ler o arquivo inteiro; antes de afirmar comportamento de runtime, citar a linha ou executar o comando.

---

## 2. Gates de aceitação (G1–G11, de §20.1)

| Gate | Comando | Estado |
|---|---|---|
| G1 build | `make build` | **não executado** (sem Docker) |
| G2 smoke | `make smoke` | **não executado** (sem Docker) |
| G3 contrato | `make version-check` | **passou** (exit 0) |
| G4 render | `make compose-check` + `make helm-check` | **não executado**: `docker` e `helm` ausentes |
| G5 plugin | `make plugin-check` | **passou** (inclui `sh -n` da entrypoint e dry-pack) |
| G6 agregado | `make verify` | **não executado** como um todo: falha em `compose-check` e `helm-check` por falta de binário. `dockerhub-check` e `ui-check` passaram. |
| G7 CI | `ci.yml` no PR | **pendente**: nenhum PR aberto ainda |
| G8 disciplina | `git log` | **parcial**: um commit por fase, mais um `fix` (ver seção 4) |
| G9 escopo | `git diff --stat` | **passou**: nenhum arquivo de `compose.yaml`, `Dockerfile*`, `charts/**`, `.github/**` tocado; `.env.example` só com comentários |
| G10 default intacto | `make -n` vs. linha de base | **passou**: byte a byte para `up`, `down`, `logs`, `superagent-*` |
| G11 nome inválido | `make -n … SA_INSTANCE='…'` | **passou**: 7 nomes inválidos e vazio saem com exit 2, sem artefato (ver seção 4) |

---

## 3. Fases: status

| Fase | Conteúdo | Commit | Estado |
|---|---|---|---|
| F1 | Contraprova do contexto de build (A1 retirado) | nenhum | **não executada**: exige imagem construída. Pendência: confirmar se `xdg-user-dirs` existe na imagem. |
| F2 | Guardas `[ -e ]` nos três `install_profile_package_link` | `9f420c4` | **concluída** (validação estática e teste isolado) |
| F3 | `SA_INSTANCE`, `superagent-logs`/`-ps`, `DSH_PROJECT`, validação de nome | `117361b` + `098a3d2` | **concluída** (G10, G11 passaram) |
| F4 | Runbook pt-BR, comentário no `.env.example`, link no `README.en.md` | `c52b4c1` + revisão final | **escrita como rascunho**. B4 e a maioria dos comandos seguem **não executados**. |
| F5 | Smoke manual de duas instâncias (`make multi-smoke`) | `b78e13d` | **escrito**; só o modo `DRY_RUN` foi testado. Execução real **não executada**. Fora de `verify` e do CI. |

---

## 3.1 Divergências em relação ao anexo `(2)` (revisão final)

Conferência item a item contra §17–§21 do anexo. O que não está listado abaixo foi entregue como descrito.

| Item do anexo | Situação | Motivo |
|---|---|---|
| A3 (defaults de `DISPLAY`/`XDG_RUNTIME_DIR`) | **Não aplicado**, como previsto em §21 | `Dockerfile:327-328` já define os dois valores (no-op comprovado) |
| A6 (comentário `dsh-projects/` no `.env.example`) | **Entregue na revisão final** | Havia faltado; agora o comentário cita a convenção de pasta-mãe |
| A5, plugins: flags `--ignore-scripts --config.auto-install-peers=false` | **Desviado**: só `--ignore-scripts` | A flag `auto-install-peers` não aparece no repo nem no pacote oficial; não consegui verificá-la |
| A5, capítulo de plugins: `DSH_HOME` e `npm_config_store_dir` | **Entregue** | `DSH_HOME` em `Dockerfile:321`; o store é a hipótese de risco com `read_only`, ainda não testada |
| A5, troubleshooting: "healthy falso-positivo" e "preso após reboot" | **Entregue** | Ambos marcados como [código] ou [validar], conforme a fonte |
| A5, "cinco capítulos" | **Desviado**: o runbook tem 7 seções | Pré-requisitos e diferenças para o fork são seções extras; o núcleo continua nos cinco capítulos |
| B4 (seletor abre em `/workspace` *e em subpastas*) | **Pendente** | Só a parte de código foi verificada; a navegação em subpastas exige runtime |

## 4. Problemas encontrados e corrigidos durante a implementação

1. **Injeção de comando no Makefile (F3, versão inicial).** `$(shell …)` com aspas simples e valor do usuário permitia `a';touch …;'`. Reproduzido e corrigido. Solução: o valor é lido com `$(value …)` e escapado para o shell (`'` vira `'\''`), sem reexpansão pelo make.
2. **Padrão padrão quebrado.** `export` antes de `?=` deixou `SA_INSTANCE` vazio e quebrou o alvo padrão. Corrigido movendo os defaults para antes do `export`, e depois o `export` foi removido por não ser mais necessário.
3. **Expansão de `$(shell)` no teste de vazio do `DSH_PROJECT` (commit `098a3d2`).** `$(if $(DSH_PROJECT), …)` expandia a variável recursiva e executava `$(shell touch …)` antes da validação. Corrigido com `$(value DSH_PROJECT)`. Foi achado pelo teste de `DSH_PROJECT` e não pelos testes iniciais, que só cobriam `SA_INSTANCE`.
4. **Runbook: afirmações sem base (corrigidas antes do commit).**
   - Variável de versão: é `DSH_IMAGE_VERSION`, não `IMAGE_VERSION`.
   - `DSH_DESKTOP_ENABLED` está fixo em `"1"` no `compose.yaml`; não é configurável.
   - `superagent-pull` puxa uma tag que pode não estar publicada; o caminho confiável é `superagent-build`.
   - A flag `--config.auto-install-peers=false` não existe no repo; removida. O padrão real é `dsh plugin --profile web add --ignore-scripts <spec>`.
   - A frase sobre `cap_drop` e `chown` foi reescrita: o container roda como `node`, não como root.
   - Versão literal removida do runbook (critério (i) do F4).
   - Hipótese do store do pnpm: a imagem de mercado já define `npm_config_store_dir`; a imagem base não. O risco vale só para a base.

---

## 5. Limitações conhecidas (para o relatório)

- **`$(shell)` em variável de ambiente.** Os testes mostram que `DSH_PROJECT` e `SA_INSTANCE`, por ambiente ou por linha de comando, com `$(shell …)` são rejeitados sem executar. Outras variáveis do Makefile (por exemplo `IMAGE`, `IMAGE_VERSION`) não foram auditadas e podem ter o mesmo padrão. Não endurecer além do escopo do F3 sem decisão explícita.
- **`SA_INSTANCE=''` é rejeitado**, de propósito: um valor vazio não tem nome de projeto válido.
- **`/tmp` é `tmpfs` com `noexec`.** Instalações nativas de plugin que escrevem em `/tmp` podem falhar. Não verificado.
- **`ps --format json` do Compose** (usado em `multi-instance-smoke.sh` para ler `Health`) depende do formato de saída da versão do Compose. **Não verificado.**

---

## 6. Pré-requisitos para validar no Pop!_OS 24

- Docker Engine ≥ 24 e Compose v2 (`docker compose version`).
- `helm` 3.x e `shellcheck` (para G4 e a lint de scripts).
- Node 22 ou 24 e `npm` (para `plugin-check`; já presentes aqui).
- ~5 GB livres para build e smoke.
- UID 1000 no usuário que cria pastas montadas em `/workspace`.

---

## 7. Passos de validação (ordem)

1. `make build` (G1) e `make smoke` (G2). Confirmar `xdg-user-dirs` (F1).
2. `make compose-check`, `make helm-check` (G4) e `make verify` (G6).
3. Runbook: executar cada bloco de comando de `docs/OPERATIONS.pt-BR.md` uma vez. Marcar **[validar]** como resolvido ou falho. Remover o aviso de rascunho só quando todos os blocos tiverem sido executados (critério (ii)).
4. B4: abrir o seletor de diretórios da Web UI e confirmar que ele parte de `/workspace` e mostra as subpastas.
5. Plugin sob `read_only`: executar a seção 4 do runbook, incluindo o restart, e confirmar com `dsh plugin --profile web list`.
6. `make multi-smoke` (F5). Confirmar que remove apenas os próprios containers e volumes, com `docker volume ls` antes e depois.
7. `make superagent-build`, `make superagent-smoke` e os alvos `superagent-*` com `SA_INSTANCE` para uma instância de teste.
8. Abrir PR e aguardar o `ci.yml` (G7).

---

## 8. Critérios de aceite (resumo)

- G1–G11 passam, ou têm justificativa escrita para cada um que não passou.
- O runbook só sai de rascunho quando todos os blocos de comando foram executados (critério (ii)).
- `make multi-smoke` deixa o host como estava, exceto pelos arquivos que o próprio teste não controla (critério (iii)).
- Nenhum alvo novo entra em `verify` nem no CI sem decisão explícita (critério (iv)).
- `docs/OPERATIONS.pt-BR.md` não cita versão literal (critério (i)).

---

## 9. Auditoria versão 3 (revisão desta rodada)

Diferença entre o anexo `(2)` e o `(3)`, verificada linha a linha:

| Ponto da v3 | Veredito | Evidência no repo |
|---|---|---|
| A3 retirado (no-op) | **Confirmado** | `Dockerfile:327-328` (linhas 10-11 do bloco `ENV`) já definem `DISPLAY=:99` e `XDG_RUNTIME_DIR` |
| A4 (gate `DSH_WEB_RELAY_DISABLED`) **rejeitado** | **Confirmado, e melhor justificado que na v2.** Desligar o relay deixa a única porta publicada sem resposta | `README.en.md:116`: a imagem mantém o DSH em `127.0.0.1:3080` e expõe um relay TCP em um IP concreto; o DSH recusa bind curinga desde `0.2.1-alpha.2`. A entrypoint só inicia o relay em `scripts/deepseek-harness-entrypoint:200` |
| A2 é o único hunk que sobrevive | **Confirmado** | `F2` (`9f420c4`) implementa só as três guardas |
| Gates G1–G11 e fases F1–F5 | **Sem mudança** entre v2 e v3 | diff das duas versões |

Consequência: a implementação não muda. A4 continua fora de escopo, agora com fundamento verificado.

## 10. Pendências atuais (consolidadas)

Origem indicada entre colchetes: `[repo]` = verificado no repositório; `[hub]` = página do Docker Hub da imagem; `[upstream]` = issues em `runzhliu/deepseek-harness-docker`; `[npm]` = registro npm do pacote oficial.

### 10.1 Bloqueadas pela falta de Docker, helm ou Pop!_OS
- F1, G1, G2, G4, G6 (parcial: falham `compose-check` e `helm-check` por falta de binário), G7 (sem PR).
- B4 em runtime, incluindo navegação em subpastas. `[hub]` documenta que a "主目录" do seletor é `/workspace`, o que confirma o código, mas não o runtime.
- Plugin sob `read_only`: reinício e `dsh plugin --profile web list`. A hipótese do store em `/tmp` continua sem teste.
- `make multi-smoke` real, e `ps --format json` do Compose.

### 10.2 Novas nesta rodada
- **Sintoma 403 cross-site (`[upstream]` issue #52, aberta em 29/11/2026).** O DSH 0.2.3 recusa `Sec-Fetch-Site: cross-site` com 403, antes de rotas e autenticação, sem opção de configuração. Atinge PWA instalado, links de outro site e retorno OIDC. A imagem deste repo usa a mesma base `0.2.3-alpha.3`, então é **afetada por herança**. O `compose.lan.yaml` (HTTPS atrás do Caddy com `--trusted-host`) é o formato em que isso aparece. **Ação feita:** linha de troubleshooting com o diagnóstico por `curl`. **Decisão pendente:** não há workaround suportado no repo; o plugin `dsh-always-on` (upstream de terceiro) resolveria parte do caso, mas não foi avaliado nem adotado.
- **`ERR_PNPM_UNEXPECTED_STORE` (`[hub]`).** Reparo documentado com `dsh-market-repair-store`, só na variante market. **Ação feita:** procedimento no runbook (4.4), marcado como não executado.
- **Super Agent pull (`[repo]` e `[hub]`).** A versão anterior do runbook desencorajava `superagent-pull` por suspeita de tag não publicada. Errado: `README.en.md:329` documenta o pull, e `[hub]` diz que as imagens `…-superagent.1` estão publicadas. **Ação feita:** runbook corrigido, com `superagent-build` como alternativa.

### 10.3 Pendências de código e cobertura
- Auditar se `IMAGE`, `IMAGE_VERSION` e outras variáveis do Makefile têm o mesmo padrão de `$(shell)` corrigido em `DSH_PROJECT`/`SA_INSTANCE`. Não auditado.
- `scripts/dsh-web-relay.test.cjs` roda em `plugin-check` e, portanto, em `make verify`. **[repo]** Passou aqui: 5/5. Cobertura confirmada.

### 10.4 Monitoramento de versão
- **Pin atual:** `@deepseek-ai/dsh@0.2.3-alpha.3`. `[npm]` confirma que é a tag `alpha` publicada (`dist-tags`: `alpha: 0.2.3-alpha.3`, `latest: 0.2.2-rc.5`). O pin está alinhado à tag alpha, não à `latest`.
- `[hub]` menciona "alpha.4 插件兼容性" (`engines.dsh`), mas `[npm]` não lista `0.2.3-alpha.4`. Não há upgrade a fazer; só acompanhar.
- Issue #38 (`[upstream]`, API de gestão de plugins): pedido de funcionalidade, sem impacto no plano.
- Issue #36 (`[upstream]`, Quick start falha): **resolvida upstream** pelo pin `0.1.7-alpha.1-r1`. Este repo já parte do pin atual; não há ação.

### 10.5 Documentação
- O runbook `docs/OPERATIONS.pt-BR.md` continua como **rascunho**. Só sai desse status quando cada bloco de comando for executado ao menos uma vez no Pop!_OS (critério (ii) do F4). Em 2026-12-02 foram executados os blocos de `make build`/`smoke`/`verify`, `make up` e o diagnóstico da §6; §3, §4 e §5 seguem sem execução.

## 11. Execução no Pop!_OS 24 (2026-12-02)

Ambiente: Docker **29.10.1**, Compose **v5.8.1**, **helm 3.x** (`/usr/local/bin/helm`), Node v26 no host, `curl`; **`shellcheck` ausente**. Worktree `deepseek-harness-dockers-cnmfs-dev`, branch `cnmfs-dev` (base `f734158`).

| Gate | Comando | Resultado |
|---|---|---|
| G1 build | `make build` | **passou** (exit 0; camadas em cache). Retagueia `docker.io/runzhliu/deepseek-harness:0.2.3-alpha.3-r1` **localmente** (id `d00b39e2ddfa`) — sobrescreve a tag do remoto. |
| G2 smoke | `make smoke` | **passou** (exit 0) |
| G3 contrato | `make version-check` | **passou**: `versions are consistent: image=0.2.3-alpha.3-r1 dsh=0.2.3-alpha.3 pnpm=10.15.1 market=1.66.9 …` |
| G4 render | `make compose-check` + `make helm-check` | **passou**: 3 renders (`compose.yaml`; `+compose.lan.yaml`; `+compose.market.yaml+compose.lan.yaml`) e `1 chart(s) linted, 0 chart(s) failed` + 2 `helm template` |
| G5 plugin | `make plugin-check` | **passou** (`sh -n` da entrypoint + `npm pack --dry-run`) |
| G6 agregado | `make verify` | **passou** (`rc=0`), incluindo `dockerhub-check`, `version-check`, `ui-check` e `dsh-web-relay.test.cjs` 5/5 |
| G7 CI | — | **pendente**: sem PR aberto |
| F5 real | `make multi-smoke` | **passou**: `multi-smoke: PASS (two isolated instances, distinct tokens, 401 without token)`; nenhum container/volume `dsh-smoke-*` sobrou. Confirma também `docker compose ps --format json` no Compose v5.8.1. |
| F1 contraprova | `docker run … --entrypoint sh` | `HOME=/workspace` (**confirma que a tese `HOME=/home/node` do anexo (2) era errada**). `XDG_CONFIG_HOME=/tmp/.config`, com `/tmp` em `tmpfs`. `xdg-user-dir` e `xdg-user-dirs-update` **ausentes** da imagem. |

Stack real: `make up` → container **healthy**; log `container Web relay: 172.16.144.2:3080 -> 127.0.0.1:3080`; `http://127.0.0.1:6080/vnc.html` → **200**; `http://127.0.0.1:3080/` sem token → **401**.

### 11.1 Issue #52 (403 cross-site): reproduzida e delimitada

`GET http://127.0.0.1:3080/` no mesmo host:

| Requisição | Status |
|---|---|
| sem token, sem header | 401 |
| sem token, `Sec-Fetch-Site: same-origin` | 401 |
| sem token, `Sec-Fetch-Site: cross-site` + `Sec-Fetch-Mode: navigate` + `Sec-Fetch-Dest: document` + UA de browser | **403** |
| **com token válido** (`?token=…`, 43 caracteres), inclusive com `cross-site` | **303** |

**Achado novo, não coberto pela §10.2:** o bloqueio atinge só a navegação **cross-site sem credencial**. A URL com `?token=` responde 303 mesmo com `Sec-Fetch-Site: cross-site`, então o sintoma "container no ar, mas inacessível" é falta de token ou origem diferente — não a #52 em si — exceto nos casos de PWA, link externo e retorno OIDC, onde a primeira navegação não carrega token. Continua **sem workaround suportado no repo**; `dsh-always-on` segue não avaliado.

### 11.2 Pendências fechadas nesta rodada

- §10.3 (`$(shell)` em outras variáveis do Makefile): **auditado**. Existe exatamente um `$(shell` no `Makefile` — linha 29, a guarda endurecida do F3 (`$(value $(1))`, `'` → `'\''`, sem reexpansão). `IMAGE`, `IMAGE_VERSION`, `NODE_IMAGE` e `PNPM_VERSION` não têm o padrão. (Risco distinto e pré-existente: `$(IMAGE)` não vai entre aspas nas linhas de `docker build`; fora do escopo do F3.)
- §10.1: F1, G1, G2, G4, G6, F5 e o formato de `ps --format json` — **executados** (tabela acima).

### 11.3 Plugin sob `read_only` + persistência do store (runbook §4) — **executado**

Teste real na instância `deepseek-harness-dockers-cnmfs-dev-deepseek-harness-1`, usando o tarball `runzhliu-dsh-browser-desktop-0.1.8.tgz` de `plugins/dsh-browser-desktop`:

| Passo | Resultado |
|---|---|
| `docker compose cp` do `.tgz` para `/home/node/.dsh/` | ok; dono `node:node` (não precisa de `chown`; `USER node` confirmado) |
| `dsh plugin --profile web add --ignore-scripts …` com `-e npm_config_store_dir=/home/node/.dsh/pnpm-store` | **falhou**: `The dependencies at "/home/node/.dsh/profiles/web/node_modules" are currently linked from the store at "/tmp/.local/share/pnpm/store/v10". pnpm now wants to use the store at "/home/node/.dsh/pnpm-store/v10"` |
| profile **novo** (`probe`) criado já com o store no volume | **instalou**: `Packages: +4 … Done in 2.3s using pnpm v10.15.1`; `list` → `@runzhliu/dsh-browser-desktop 0.1.8` |
| `docker compose restart` + `list` | **sobreviveu**: `@runzhliu/dsh-browser-desktop 0.1.8` ainda listado; container `healthy`; store com 2.4M em `/home/node/.dsh/pnpm-store` |
| profile `web` após restart | mantém só `@runzhliu/dsh-browser-desktop link:../../test-plugin` (plugin embutido na imagem, não instalado no store) |

**Conclusão:** a hipótese da §4.3 estava **correta** e agora está medida. A receita `-e npm_config_store_dir=…` do runbook **não funciona em volume já inicializado** (o `web` está ligado ao store de `/tmp`); funciona para profile novo. O erro de store divergente — que a §4.4 atribuía só à variante market — **também ocorre na imagem base**, e lá sem `dsh-market-repair-store` (confirmado ausente; só existe `/usr/local/bin/dsh`). Runbook §4.1–§4.4 corrigido com a receita verificada.

### 11.4 Super Agent (`make superagent-smoke`) — **passou**

Contrato devolvido pela imagem `0.2.3-alpha.3-r1-superagent.1`: `superagent 0.1.0`, `gh 2.103.3`, `uid 1000`, `authenticatedWeb: true`, `publishedLoopbackPort: true`, `crossOriginRejected: true`, `initiallyPaused: true`, `sourcesOff: true`, `persistedSettings: true`, `existingProfilePreserved: true`, `modelRequestsMade: false`, `repositoryConnected: false`. Dois pontos relevantes: `publishedLoopbackPort: true` confirma que o relay é o que publica `127.0.0.1:3080` (A4 segue corretamente rejeitado), e `crossOriginRejected: true` mostra que o smoke **espera** a rejeição cross-origin como contrato — a #52 é comportamento do DSH 0.2.3, não regressão desta imagem. `modelRequestsMade: false` = nenhuma chamada de modelo no teste.

### 11.5 Continua em aberto

- **B4** (seletor de pasta da Web UI): **parcialmente verificado**. A Web UI autentica e carrega no Chromium da própria imagem (CDP em `127.0.0.1:9222`, navegação para `/?token=…` → `303` → `/`, screenshot da tela de configurações). O *picker* de pasta em si não foi clicado: exige interação humana na tela do no VNC.
- **`make superagent-up`/`down`/`ps` com `SA_INSTANCE`** (F3 em runtime): só o smoke rodou; os alvos de ciclo de vida seguem sem execução.

### 11.6 Super Agent em ciclo de vida real (runbook §3) — **executado**

| Passo | Resultado |
|---|---|
| Nome inválido (`SA_INSTANCE='SA2_bad'`) | recusado **antes** de qualquer comando: `Makefile:127: *** invalid Compose project name in SA_INSTANCE='SA2_bad': use lowercase letters, digits, '-' or '_', starting with a letter or digit.  Stop.` |
| `SA_INSTANCE=sa2 DSH_PORT=3082 DSH_DESKTOP_PORT=6082 DSH_SUPERAGENT_WORKSPACE=~/projetos/sa2 make superagent-up` | subiu `sa2-deepseek-harness-1`, imagem `…:0.2.3-alpha.3-r1-superagent.1`, **healthy**, `127.0.0.1:3082->3080`, `127.0.0.1:6082->6080` |
| `make superagent-ps` | mostra a instância `sa2` com imagem e comando corretos |
| Log do `sa2` | `Super Agent initialized in its dedicated volume; sources and processing are off until configured.` + `container Web relay: 172.16.160.2:3080 -> 127.0.0.1:3080` + `dsh web: …?token=…` |
| Isolamento | `3082` → `401` (precisa de token) e a instância principal em `3080` continuou `401`/healthy; portas e volumes distintos |
| `make superagent-down` | removeu **só** o container do `sa2`; a instância principal seguiu healthy |

### 11.7 Persistência, backup e restauração (runbook §5) — **executado, com incidente**

- Backup: `dsh-home` de 101M → `~/dsh-backups/dsh-home-2026-12-02.tgz` de **47M**, criado como usuário comum (uid 1000 lê os arquivos `node`).
- Restauração: **falha como usuário comum** (cascata de `tar: …: Cannot open: No such file or directory`, 0 arquivos restaurados) e **funciona como root com `--same-owner`**; validação por `diff` das listas de caminhos: **idênticas**, 1124 entradas / 451 arquivos, donos `node:node`, `.credentials.yaml` e `profiles/web` de volta, `dsh plugin --profile web list` igual ao de antes.
- **Incidente (2026-12-02):** o teste do §5.3 usou `DSH_PROJECT=dshprobe-cnmfs docker compose down -v`. `DSH_PROJECT` é variável **do Makefile**, não do `docker compose`: o comando rodou no projeto **padrão** e apagou a instância principal e o **volume** `dsh-home`. Recuperado na hora a partir do backup da §5.2 (dsh-home íntegro — 117M, 455 arquivos, novo token). O `/workspace` **não** foi atingido: `docker inspect` mostra `bind → /workspace` com `Source=/home/cnmfs/dsh-projects/dsh-workspace`, e `down -v` só remove volumes nomeados. O runbook ganhou a §5.4 com a forma correta e a §6 ganhou a linha de diagnóstico.

### 11.8 Critério (i) e §8

- `docs/OPERATIONS.pt-BR.md` **não cita versão literal de imagem**: o cabeçalho citava `Docker 29.10.1`/`Compose v2.39.1` (o Compose medido é **v5.8.1** — número errado) e foi reescrito. Restam apenas evidências de medição (plugin `0.1.8`, `pnpm 10.15.1`) e IPs/portas.
- Critério (iv): nenhum alvo novo em `verify`/CI (Makefile intocado nesta rodada).

### 11.9 G7 (PR + `ci.yml`) — PR aberto, **CI não roda: `main` não tem `.github/`**

- PR aberto: **#3** `https://github.com/camillanapoles/deepseek-harness-dockers/pull/3` (base `main`, head `cnmfs-dev`), `MERGEABLE`, não é draft. Checks do GitHub: só `CodeRabbit skipping` e `Copilot Code Review`.
- **Nenhum run de `ci.yml` foi criado.** Diagnóstico: `git ls-tree -r --name-only origin/main | grep '^\.github/'` → **vazio**: o `main` não tem `.github/` nenhum. Esta branch é que **introduz** os 10 arquivos de `.github/` (incluindo `ci.yml`). O GitHub registra workflow a partir do branch base/default; `gh api …/actions/workflows` lista **um só** workflow (`copilot-pull-request-reviewer`) e `gh run list --workflow ci.yml` devolve **404**.
- Consequência para o critério G7: ele **não é validável neste PR** — o `ci.yml` só passa a existir para o GitHub quando entrar em `main` (num merge ou num PR que o adicione à base). Não é falha do PR; é estado do repositório.
- Opções (decisão aberta, não tomada aqui): (a) fazer merge deste PR e, no PR seguinte, o `ci.yml` já roda; (b) abrir um PR mínimo só com `.github/` primeiro, para então exercitar o CI.
- **G7**: abrir PR e aguardar `ci.yml`.
- **`shellcheck` ausente** no host: a lint de scripts não foi executada.
- Blocos do runbook que exigem browser ou reboot real seguem `[validar]`.
