# Handoff: trilha Docker / Pop!_OS (multi-projetos e super-agentes)

Documento para retomar o trabalho sem reler o histórico. Fonte completa: `docs/analysis/plano-final-implementacao.md`.

## 1. Estado

- Branch de trabalho: `cnmfs-dev` no worktree `/home/cnmfs/deepseek-harness-dockers-cnmfs-dev` (base `f734158`; PR #2 do `arena/46a8b9f3-deepseek-harness-dockers` já mesclado). O repo principal `/home/cnmfs/deepseek-harness-dockers` fica em `main` (`769fdea`).
- **2026-12-02:** G1, G2, G3, G4, G5, G6 e F5 executados com sucesso no Pop!_OS 24; issue #52 reproduzida e delimitada. Tabela em `docs/analysis/plano-final-implementacao.md` §11.
- Commits desta trilha, em ordem:

| Commit | Conteúdo |
|---|---|
| `9f420c4` | F2: guardas `[ -e ]` nos três links de plugin da entrypoint |
| `117361b` | F3: `SA_INSTANCE`, `superagent-logs`/`-ps`, `DSH_PROJECT` opcional |
| `098a3d2` | Correção de F3: `$(shell)` não é mais executado no teste de vazio do `DSH_PROJECT` |
| `c52b4c1` | F4: `docs/OPERATIONS.pt-BR.md` (rascunho), comentários no `.env.example`, link no `README.en.md` |
| `b78e13d` | F5: `scripts/multi-instance-smoke.sh` e `make multi-smoke` (fora de `verify` e do CI) |
| `be9a3a4` | Plano final consolidado |
| `3cf7c08` | Revisão contra a auditoria v2: `dsh-projects/` no `.env.example`, troubleshooting, seção de diferenças para o fork |
| `b81cf02` | Auditoria v3 consolidada, pendências atuais, correção do `superagent-pull` no runbook |

## 2. Decisões que não devem ser revertidas sem motivo novo

- **Alvo:** Docker no Pop!_OS 24. Não é Termux, Android nem `cdocker`. Não portar pins `alpha.2` do sem S.
- **A3 (defaults de `DISPLAY`/`XDG_RUNTIME_DIR`): não aplicar.** `Dockerfile:327-328` já os define.
- **A4 (gate `DSH_WEB_RELAY_DISABLED`): não aplicar.** O relay é o que torna `127.0.0.1:3080:3080` funcional (`README.en.md:116`, entrypoint linha 200).
- **`superagent-pull` é o caminho documentado.** As imagens `…-superagent.1` estão publicadas (`README.en.md:329`, Docker Hub). `superagent-build` é alternativa.
- **Sem `latest`.** Versões fixas. O pin `0.2.3-alpha.3` é a tag `alpha` publicada no npm.
- **`--config.auto-install-peers=false` não está no runbook.** Não verificada no repo nem no pacote oficial.
- **Validação de nome:** `^[a-z0-9][a-z0-9_-]*$`, sempre com `$(value …)`. Nunca `$(if $(VAR), …)` sobre variável que pode conter `$(shell)`.

## 3. Pendências, por bloqueio

### 3.1 Exigem Docker, `helm` ou Pop!_OS

**Status 2026-12-02:** F1, G1, G2, G4, G6, F5 e o formato `ps --format json` executados e passando (plano §11).

| Item | O que fazer | Gate |
|---|---|---|
| F1 | `make build`; confirmar se `xdg-user-dirs` existe na imagem | **feito**: `HOME=/workspace`, `XDG_CONFIG_HOME=/tmp/.config`, `xdg-user-dir` ausente |
| Smoke | `make smoke` | **passou** |
| Render | `make compose-check` e `make helm-check` | **passaram** |
| Agregado | `make verify` completo | **passou** (`rc=0`) |
| CI | Abrir PR e aguardar `ci.yml` | **PR aberto (#3)**, mas o `ci.yml` **não roda**: `origin/main` não tem `.github/` (a branch é que introduz os workflows). `gh api …/actions/workflows` só vê o `copilot-pull-request-reviewer`; `gh run list --workflow ci.yml` → 404 (plano §11.9) |
| B4 | Abrir o seletor da Web UI: começa em `/workspace` e navega por subpastas | **parcial**: UI autentica e carrega (screenshot via CDP); o picker exige clique humano no noVNC |
| Plugin sob `read_only` | Instalar, `docker compose restart`, `dsh plugin --profile web list` | **feito**: store de `/tmp` trava o profile `web`; profile novo com store no volume sobrevive ao restart (plano §11.3) |
| Multi-instância | `make multi-smoke` real; conferir que remove só o próprio projeto | **passou**, sem resíduo |
| Compose JSON | `docker compose ps --format json` (usado em `multi-instance-smoke.sh`) | **confirmado** (Compose v5.8.1) |
| Runbook | Executar cada bloco de comando ao menos uma vez; só então tirar o status de rascunho | **quase lá**: §3, §4, §5 e §6 executados; falta só o picker (B4). Cabeçalho reescrito com o status real (plano §11.5–11.8) |
| Super Agent | `make superagent-smoke` | **passou** (contrato completo; `crossOriginRejected: true`) |
| Cross-site 403 | Rodar o `curl` de diagnóstico do runbook §6 | issue upstream #52 |

### 3.2 Não dependem de Docker (podem ser feitas agora)

- Auditar `IMAGE`, `IMAGE_VERSION` e demais variáveis do Makefile quanto ao padrão `$(shell)`. → **feito**: o único `$(shell` é a linha 29 (guarda do F3); as demais não têm o padrão.
- Decidir sobre o sintoma 403 cross-site (issue upstream #52). Não há workaround suportado no repo. O plugin `dsh-always-on` foi citado pelo upstream, mas não foi avaliado. → **delimitado**: só atinge navegação cross-site sem credencial; `?token=` responde 303. Segue sem workaround; a decisão aberta é adotar `dsh-always-on` ou esperar o upstream.

## 4. Como validar sem Docker

```bash
make version-check && make dockerhub-check && make plugin-check && make ui-check
sh -n scripts/deepseek-harness-entrypoint
DRY_RUN=1 bash scripts/multi-instance-smoke.sh
```

Conferir a saída padrão do Makefile contra a linha de base (G10). A linha de base está em `/tmp/validation/make-n-baseline.txt`, que fica fora do repo e pode ter sumido. Para recriar, gere `make -n` antes de qualquer mudança no Makefile e compare depois.

Conferir injeção (G11) com um nome que contenha `$(shell touch …)`: deve sair com exit 2 e sem criar arquivo.

Esperado hoje: `version-check`, `dockerhub-check`, `plugin-check`, `ui-check` = 0. `compose-check` e `helm-check` = 127 (binário ausente).

## 5. Fontes

- Auditoria v3 (anexo): `/tmp/arena-coding-uploads/auditoria-…(3).md`. Fora do repo. Se sumir, o conteúdo relevante está em `plano-final-implementacao.md`.
- Página do Docker Hub `runzhliu/deepseek-harness`: documenta `ERR_PNPM_UNEXPECTED_STORE`, a "主目录" = `/workspace` e os caminhos publicados.
- Issues upstream em `runzhliu/deepseek-harness-docker`: #52 (403 cross-site, aberta), #36 (Quick start, resolvida), #38 (API de plugins, pedido de funcionalidade).
- npm `@deepseek-ai/dsh`: `alpha` = `0.2.3-alpha.3`, `latest` = `0.2.2-rc.5`.

## 6. Próximo passo recomendado

1. ~~No Pop!_OS: `make build`, `make smoke`, `make verify`.~~ **feito em 2026-12-02**, tudo passando.
2. ~~Rodar `make multi-smoke`.~~ **feito**: PASS, sem resíduo.
3. ~~Executar os blocos do runbook que ainda exigem browser/reboot.~~ **feito**: §3 (Super Agent com `SA_INSTANCE`, F3 recusando nome inválido), §4 (plugin/store) e §5 (backup + restore real + `down`/`up`). **Incidente registrado**: `DSH_PROJECT` é do Makefile, não do Compose; um `down -v` mal apontado apagou a instância principal e o **volume** `dsh-home` (recuperado do backup). O `/workspace` é **bind mount** de `~/dsh-projects/dsh-workspace` e não foi afetado (runbook §5.4).
4. B4 exige o clique humano no picker de pasta da Web UI — a UI autentica e carrega, mas o seletor é um `input` nativo do navegador.
5. G7 é estrutural: o `ci.yml` só passa a rodar quando `.github/` estiver no `main`. Decidir entre (a) fazer merge do PR #3 e exercitar o CI no PR seguinte, ou (b) abrir antes um PR mínimo só com `.github/`.
6. Depois: decidir sobre `dsh-always-on` ou esperar a #52.
