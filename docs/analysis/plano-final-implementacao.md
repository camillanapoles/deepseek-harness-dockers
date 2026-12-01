# Plano final de implementação (trilha Docker / Pop!_OS)

Consolidação do plano `auditoria-…(2).md` (§15–21), validado contra o repositório e o pacote oficial `@deepseek-ai/dsh@0.2.3-alpha.3`. Branch: `arena/46a8b9f3-deepseek-harness-dockers`, base `769fdeac`.

**Escopo:** multi-projetos e super-agentes em Docker no Pop!_OS 24. Não é Termux, Android nem `cdocker`. Não se portam pins `alpha.2` do sem S.

**Honestidade de execução:** este ambiente não tem Docker, `helm` nem `shellcheck`. Tudo que depende de build, runtime ou render foi **escrito, mas não executado**. Essas validações estão marcadas abaixo como *não executadas* e devem rodar no Pop!_OS.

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

## 9. Pendências explícitas

- F1, G1, G2, G4, G6 (parcial), B4 em runtime, plugin sob `read_only`, execução do `multi-smoke`, `xdg-user-dirs` na imagem, `ps --format json`, e a conferência de `$(shell)` nas demais variáveis do Makefile.
- O runbook continua marcado como rascunho.
