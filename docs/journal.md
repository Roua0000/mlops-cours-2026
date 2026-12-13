# Journal de bord du binôme

<!--
Mode d'emploi (à garder en tête du fichier) :
- Une entrée par séance (et par session de travail importante hors séance), la plus récente en bas.
- 3 à 5 lignes : qui a piloté, ce qui a été fait, ce qui a bloqué ou ce qui a été appris,
  la prochaine étape. Pas de roman : c'est un outil de pilotage, pas un rapport.
- Titre d'entrée au format exact « ## S<n> — AAAA-MM-JJ — <sujet> » (date réelle) :
  le pré-contrôle de rendu (make check-m10) compte les entrées datées.
- Liez les PR, issues et ADR (#12, docs/adr/0003-...). Les problèmes non résolus restent
  visibles : c'est précisément ce qui aide l'enseignant à vous débloquer.
- L'entrée d'exemple ci-dessous (date AAAA-MM-JJ) n'est pas comptée ; supprimez-la
  quand vous aurez écrit la vôtre.
-->

**Binôme :** @Roua0000 (Roua Khmakhem), @majdoub02
**Repo :** https://github.com/Roua0000/mlops-cours-2026 (option B ; repo du binôme : https://github.com/majdoub02/mlops-cours-2026)
**Dataset :** german-credit (fil rouge)
**Extensions :** @Roua0000 → ext/batch-scoring · @majdoub02 → [À compléter]

<!-- Vos entrées commencent ici. Modèle :

## S1 — AAAA-MM-JJ — Lab 0 : setup

- **Pilote / copilote :**
- **Fait :**
- **Bloqué / appris :**
- **Prochaine étape :**

-->

## S12 — 2026-12-12 — Remise à niveau du socle (Labs 0 à 8) et extension batch-scoring

- **Pilote / copilote :** @Roua0000 (seule, option B)
- **Fait :** reprise traçable des corrections officielles `upstream/solution/m0` à `m8` (PR #1 à #9, commits « Reprise traçable de la correction officielle ») ; labs rejoués sur mon cluster kind avec les scripts e2e ; `make check-m0` à `make check-m5` verts. Extension `ext/batch-scoring` : Job Kubernetes, tests, ADR-0002.
- **Bloqué / appris :** SeaweedFS en CrashLoop (variable `S3_PORT` injectée par le Service : `enableServiceLinks: false`) ; webhook KServe qui refuse les `LLMInferenceServiceConfig` (filtrées en mode léger) ; `alpine/git` v2.52 sans `git daemon` (serveur Git de l'e2e du Lab 6) ; `kubectl wait application/…` ambigu avec le CRD Application de KFP (nom complet `applications.argoproj.io`).
- **Prochaine étape :** checks des Labs 6 à 8 verts, déploiement Cloud Run (projet Google Cloud `mlops-scoring-credit`), rapport et poster, revue croisée des PR avec @majdoub02.

