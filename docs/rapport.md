<div class="cover">

# Scoring de crédit — du notebook à la production

**Rapport technique du mini-projet MLOps** · Cycle ingénieur, ITBS Nabeul · Décembre 2026

| | |
|---|---|
| Dataset | Statlog German Credit (UCI, CC BY 4.0), cible `credit_risk`, classe positive `bad` |
| Membre | Roua Khmakhem — [@Roua0000](https://github.com/Roua0000) — extension `ext/batch-scoring` ★★ |
| Binôme | [@majdoub02](https://github.com/majdoub02) — extension : à compléter par @majdoub02 |
| Organisation | Option B (deux repos coordonnés) |
| Repo | <https://github.com/Roua0000/mlops-cours-2026> |
| Projet en ligne | déploiement Google Cloud Run prévu (projet `mlops-scoring-credit`), URL à ajouter |
| Commit du tag `final` | à renseigner au tag `final` |

</div>

## 1. Résumé exécutif

Une banque doit décider d'accorder ou de refuser un crédit à la consommation. Nous servons une
régression logistique qui estime la probabilité qu'un demandeur soit un mauvais payeur, et
nous l'avons menée du notebook à la production avec toute la chaîne du cours : données
versionnées (DVC sur S3), pipeline orchestré par Kubeflow Pipelines avec gates de validation,
registre MLflow, service KServe avec canary, CI/CD GitOps (GitHub Actions + Argo CD),
ré-entraînement déclenché par la dérive, monitoring Prometheus/Grafana/Loki, et gouvernance
(scans, équité, explicabilité, model card).

Trois chiffres : **ROC AUC 0,809** (gate de promotion : 0,70) au seuil de décision
**0,318** fixé par la matrice de coûts (5:1), soit un rappel de 88 % sur les mauvais payeurs ;
**P95 = 200 ms à 362 requêtes/s** (100 utilisateurs simultanés, 0 % d'erreur) ; boucle
**dérive → ré-entraînement → mise en production sans intervention en 509 s**. Les
vérifications automatiques du cours sont vertes sur mon cluster : Labs 0 à 7 à 100 % (148/148 vérifications), Lab 8 à 22/29 (l'image distroless attend un accès au registre `dhi.io`).

Mon extension, `ext/batch-scoring`, ajoute un **Job Kubernetes** qui score un fichier entier de
demandes déposé sur S3, avec le même modèle, le même seuil et le même contrat de données que
l'API, en isolant les lignes invalides.

## 2. Cas d'usage et données

**Contexte.** Le crédit à la consommation est un cas **à haut risque** au sens de l'AI Act
(annexe III, évaluation de la solvabilité) : la décision doit être explicable, équitable et
traçable. Un modèle simple et bien gouverné est donc préférable à un modèle opaque. La
baseline (classe majoritaire « good ») aurait un rappel nul sur les mauvais payeurs : c'est
précisément l'erreur la plus coûteuse.

**Données.** 1 000 demandes (1973-1975), 7 variables numériques (durée, montant, âge…) et 13
catégorielles (historique, épargne, emploi…). 30 % de mauvais payeurs. Split 80/20 stratifié,
graine 42. Tout est décrit dans `dataset.yaml`, seul fichier à changer pour un autre dataset ;
fiche détaillée : `docs/dataset-card.md`.

**Matrice de coûts.** Accorder un crédit à un mauvais payeur (faux négatif) coûte **5** ;
refuser un bon payeur (faux positif) coûte **1**.

**Attributs sensibles.** Âge (`<25` / `>=25`), `personal_status` (statut et sexe),
`foreign_worker`. Ils ne sont pas retirés du modèle (voir section 7) mais analysés au Lab 8 et
surveillés en production (métrique `ml_predictions_by_group_total`).

## 3. Architecture du socle

```text
src/download.py ─► DVC (s3://dvc-store, SeaweedFS) ─► GX (gate données) ─► prepare ─► train
                                                                                   │
   KFP scoring-pipeline (Airflow en comparaison)        evaluate ─► gate (AUC ≥ 0,70) ─► MLflow
                                                                          scoring-model@champion
                                                                                   │ export ONNX
 git push ─► GitHub Actions : ruff, pytest, image ghcr.io/.../scoring-api, commit GitOps staging
                                                                                   │
 Argo CD (auto-sync, selfHeal) ─► KServe : scoring-staging │ scoring (prod, canary Knative)
                                                                                   │
 Prometheus ◄─ /metrics ◄─ API ─► journaux JSON ─► Alloy ─► Loki ─► CronJob Evidently (PSI)
   └─ alertes ─► Alertmanager                     dérive ─► webhook CT ─► KFP ct-pipeline ─► gate
 Job scoring-batch (extension) : CSV sur S3 ─► @champion ─► prédictions + rejets sur S3
```

| Brique | Ce qu'elle fait ici |
|---|---|
| DVC + SeaweedFS | `dvc repro` reconstruit données et modèle depuis un clone neuf ; `dvc push` vers le S3 du cluster |
| MLflow | expérience `scoring`, registre `scoring-model`, alias `@champion` ; le seuil de décision est un param du run |
| KFP | `scoring-pipeline` (Lab 2-3) et `ct-pipeline` (ré-entraînement), chaque étape dans l'image du projet |
| Great Expectations | contrat de 67 règles généré depuis `dataset.yaml` et les données d'entraînement |
| KServe (Knative) | ISVC `scoring-model`, autoscaling KPA, canary par révision |
| Argo CD | `k8s/overlays/{staging,prod}` : une mise en production = un commit |
| Prometheus, Grafana, Loki | trafic, latence, scores, refus par groupe, dérive (PSI) |

Choix justifiés dans les ADR : [ADR-0001](adr/0001-seuil-de-decision-cout-metier.md) (seuil de
décision par la matrice de coûts), [ADR-0002](adr/0002-batch-scoring-job-kubernetes.md)
(scoring batch par Job Kubernetes).

## 4. Modèle et validation

**Modèle.** Régression logistique (`C = 0,1`, `class_weight = balanced`) sur un
`ColumnTransformer` (standardisation + one-hot). Métrique de promotion : ROC AUC (insensible
au seuil), gate à 0,70.

**Seuil de décision.** Pour des probabilités calibrées, le seuil qui minimise le coût est
C_FP / (C_FP + C_FN) = 1/6. Les poids de classes gonflent les probabilités d'un facteur
k ≈ 2,33 : le seuil équivalent est k / (k + 5) = **0,318** (ADR-0001). Il est loggé dans
MLflow, copié dans `metadata.json` à l'export ONNX, puis lu par l'API et par le batch.

| Jeu de test (200 demandes) | Valeur |
|---|---|
| ROC AUC / average precision | 0,809 / 0,646 |
| Rappel / précision (`bad`) | 0,883 / 0,421 |
| Matrice de confusion | 53 VP, 7 FN, 73 FP, 67 VN |
| Coût métier (5·FN + FP) | 108 |

**Ce que bloquent les gates.** (1) Données : un lot hors contrat arrête le pipeline avant
l'entraînement ; la démo `test_bad_data` du Lab 3 échoue comme prévu, et une dérive ×2 sur la
durée et l'âge a été refusée pendant mes essais (section 10). (2) Dérive : Evidently compare le
lot courant à `train.csv` (KS/χ², PSI) ; au-delà de 10 % de variables dérivées, le webhook CT
lance un ré-entraînement. (3) Modèle : un challenger n'est promu que s'il passe la gate
d'AUC et les tests comportementaux (invariance, monotonie).

## 5. Mise en service : KServe et cloud

**KServe.** L'image FastAPI + ONNX Runtime (Lab 4, 11 ko de modèle) est servie en mode Knative
dans le namespace `scoring`. Autoscaling KPA de 1 à 5 pods. Benchmark Locust sur mon portable
(cluster kind à 3 nœuds, Locust sur le même poste) :

| Charge | Requêtes | RPS | P50 | P95 | P99 | Erreurs |
|---|---|---|---|---|---|---|
| 100 utilisateurs | 10 520 | 362 | 24 ms | 200 ms | 340 ms | 0 % |
| 500 utilisateurs | 17 509 | 578 | 490 ms | 750 ms | 950 ms | 0 % |
| 1 000 utilisateurs | 20 096 | 607 | 1 000 ms | 1 700 ms | 5 300 ms | 0 % |
| Lots de 50 demandes (20 util.) | 1 631 | 86 | 9 ms | 16 ms | 22 ms | 0 % |

Le débit plafonne vers 600 requêtes/s au-delà de 500 utilisateurs : le poste sature (Locust
consomme lui-même plusieurs cœurs). **SLO retenu : P95 < 300 ms jusqu'à 350 requêtes/s,
erreurs < 0,1 %**, tenu à 100 utilisateurs. Le regroupement par lots divise la latence par
requête : c'est l'argument de l'extension batch.

**Canary.** La v2 a été déployée à 10 % : 176 réponses en 2.0.0 et 24 en 2.1.60 sur
200 appels (attendu : 20 ± 4,2), puis retour à 0 % et promotion à 100 % par commits Git.

**Cloud.** Le déploiement public est prévu sur **Google Cloud Run** (crédit étudiant, projet `mlops-scoring-credit`, région `europe-west1`) à partir de l'image que publie la CI, `ghcr.io/roua0000/mlops-cours-2026/scoring-api:2.1.<run>` (package public, port 8000, modèle ONNX embarqué). Procédure : `gcloud run deploy scoring-api --image … --port 8000 --allow-unauthenticated --max-instances 2`, ou la console. Alerte de budget à créer à l'ouverture. L'URL HTTPS et son QR code seront ajoutés au README et au poster une fois le service en ligne.

## 6. Exploitation : CI/CD, monitoring, incidents

**Un commit.** `git push` sur `main` → GitHub Actions : ruff, pytest, image publiée sur
`ghcr.io/roua0000/mlops-cours-2026/scoring-api:2.1.<run>`, test de fumée, puis commit du
nouveau tag dans `k8s/overlays/staging` ; Argo CD l'applique en moins d'une minute. La prod ne
bouge que par un commit humain (canary 10 % puis promotion).

**Une dérive.** `trigger_ct detect` a mesuré une dérive sur 15 % des variables (`duration`,
`credit_amount`, `age`) → webhook → run KFP `ct-pipeline` → gate → nouveau `@champion` (v11)
→ export ONNX → CI → canary 10 % → promotion, **sans intervention, en 509 s**.

**Monitoring.** kube-prometheus-stack (Prometheus, Alertmanager, Grafana), Pushgateway, Loki et Alloy. L'API expose `/metrics` (trafic, latence, scores, décisions, refus par groupe sensible), scrapées par un PodMonitor. Le dashboard `scoring-overview` est versionné ; 6 règles d'alerte (`scoring.alerts`) sont routées vers Slack par une AlertmanagerConfig. Un CronJob Evidently calcule chaque heure un PSI par variable à partir des prédictions journalisées dans Loki et le pousse au Pushgateway (`ml_drift_score`).

**Incidents réellement rencontrés** (diagnostic → correction, tous commités) :

| Symptôme | Diagnostic | Correction |
|---|---|---|
| SeaweedFS en CrashLoop | Le Service `s3` injecte `S3_PORT=tcp://…`, lu comme port | `enableServiceLinks: false` |
| Installation KServe refusée | Le webhook `llmisvc` rejette les `LLMInferenceServiceConfig` | filtrées en mode léger |
| Serveur Git de l'e2e en CrashLoop | `alpine/git` v2.52 n'embarque plus `git daemon` | `apk add git-daemon` au démarrage |
| `kubectl wait application/…` introuvable | collision avec le CRD `Application` installé par KFP | nom complet `applications.argoproj.io` |
| Argo CD ne synchronise plus | webhook KServe injoignable (contrôleur tombé sous la charge) | redémarrage du contrôleur, contrôle avant chaque lab |
| Suivi du run CT perdu | le `port-forward` KFP tombe sous la charge | suivi tolérant aux coupures (`wait_run`) |

## 7. Gouvernance

**Sécurité de la chaîne.** Trivy sur l'image : 0 vulnérabilité critique. ModelScan détecte un
pickle malveillant (opérateur `posix.system`) et rien sur l'ONNX ni sur le skops : on ne sert
que l'ONNX. Aucun secret dans Git (`.env` ignoré, jeton du webhook CT hors du repo), API
exécutée sous un ServiceAccount minimal (`scoring-sa`).

**Équité** (Fairlearn, jeu de test, seuil 0,318) : sur le champion v13, taux de refus global 58 %, coût métier 104.

| Attribut | Écart de taux de refus | Ratio d'acceptation (règle des 4/5) | Écart d'égalité des chances |
|---|---|---|---|
| Âge (`<25` / `>=25`) | 0,14 | 0,69 | 0,05 |
| `personal_status` | 0,20 | 0,60 | 0,33 |
| `foreign_worker` | 0,25 | 0,62 | 0,27 |

Les trois attributs sont **sous la règle des 4/5** : les moins de 25 ans, les femmes
divorcées/mariées et les travailleurs étrangers sont plus souvent refusés. Ces écarts suivent
en partie des taux de défaut réellement différents (49 % chez les moins de 25 ans contre 25 %),
et deux groupes comptent moins de 30 demandes (intervalles de confiance larges). Les
atténuations testées (retrait de l'attribut, ThresholdOptimizer, ExponentiatedGradient)
ont des effets contrastés : selon la méthode et l'attribut, le coût métier varie de −5 % à
+136 % (`reports/fairness_mitigated.json`) ; aucune n'est déployée sans décision métier. Le taux de refus par groupe est surveillé en production.

**Explicabilité.** SHAP global : le statut du compte courant, la durée et l'historique de
crédit dominent. Deux cas locaux commentés dans `reports/explanations_local.md` (un refus net
porté par un compte à découvert et une longue durée, une acceptation nette portée par
l'épargne et l'historique).

**AI Act.** Système à haut risque (annexe III) : gestion des risques, qualité des données
(contrat GX), journalisation (Loki), transparence (model card), contrôle humain (mise en prod
par commit), robustesse (gates, canary). Détails : `model-card/model-card.md` et
`reports/compliance-ai-act.md`.

## 8. Extension de Roua Khmakhem — `ext/batch-scoring` ★★ (C3)

**Objectif.** Scorer un fichier entier de demandes (le lot du jour, un portefeuille à revoir
après un changement de modèle) à côté du service en ligne, sans le charger.

**Architecture.** Un **Job Kubernetes** (namespace `scoring-batch`) construit sur l'image du
pipeline (mêmes versions de scikit-learn et de MLflow que l'entraînement) :

1. charge `models:/scoring-model@champion` et son seuil `decision_threshold` ;
2. lit le CSV sur S3 **par morceaux** (`--chunksize`) : mémoire bornée ;
3. valide chaque ligne avec les règles **lues dans la suite Great Expectations du Lab 3**
   (bornes numériques, modalités connues, valeurs manquantes) : les lignes invalides partent
   dans `rejects.csv` avec la règle violée ;
4. écrit `predictions.csv` (row_id, probabilité, décision, version du modèle, horodatage) et
   `summary.json` sur S3 ; invariant vérifié : lignes en entrée = scorées + rejetées ;
5. pousse ses métriques (durée, lignes/s, taux de rejet) au Pushgateway du Lab 7, et les écrit
   en JSON structuré dans les journaux.

**Démonstration.** Sur mon cluster (`bash batch/e2e.sh`, modèle `@champion` v13) :

| Étape | Résultat |
|---|---|
| Fichier déposé sur S3 | 203 demandes (200 du jeu de test + 3 invalides : `duration = "abc"`, `duration = -999999`, `checking_status = "INCONNU"`) |
| Job Kubernetes | 200 scorées + 3 rejetées, chacune avec sa raison ; 203 = 200 + 3 |
| Rejeu (même fichier, même modèle) | `predictions.csv` identique octet pour octet (sha256 `b79d7181…`) |
| Cohérence avec l'API KServe (50 demandes) | **50/50 décisions identiques**, écart max de probabilité 5,3·10⁻⁷ (sklearn vs ONNX) |
| Métriques au Pushgateway | `batch_scoring_rows{status}`, durée, lignes/s, taux de rejet (1,5 %) |

Débit sur un fichier 100 fois plus gros (20 000 lignes rééchantillonnées, scoring local) :

| Morceau (lignes) | Durée | Lignes/s |
|---|---|---|
| 1 000 | 6,4 s | 3 140 |
| 10 000 | 9,5 s | 2 108 |
| 50 000 (fichier en un morceau) | 3,6 s | 5 517 |

À comparer aux ≈ 360 requêtes/s de l'API à 100 utilisateurs : pour un lot, le Job est 6 à 15
fois plus rapide sans consommer la capacité de la prod. La mémoire reste bornée par la taille
du morceau ; la variabilité des mesures vient du poste partagé avec le cluster.

**Tests** (`tests/test_batch_scoring.py`, 7 tests, exécutés par la CI) : autant de lignes en
sortie qu'en entrée ; lignes invalides isolées ; colonne manquante = échec du job ; rejeu
identique quel que soit le découpage ; **cohérence avec l'API** (mêmes probabilités à 1e-5,
mêmes décisions) ; Pushgateway injoignable = avertissement, pas un échec.

**ADR-0002.** Job Kubernetes plutôt qu'appels ligne à ligne à l'API (qui chargeraient la prod
et n'isolent pas les rejets) ou qu'un composant KFP (plus lourd pour un simple fichier).

**Limites et suite.** Le batch utilise le pipeline scikit-learn et l'API le graphe ONNX : le
test de cohérence surveille l'écart. Suite : CronJob quotidien, partitionnement en plusieurs
pods pour les très gros fichiers, sortie Parquet.

## 9. Extension du binôme — @majdoub02

Section rédigée par @majdoub02 (option B : l'extension est dans son repo). [À compléter par le binôme.]

## 10. Compromis, difficultés, améliorations

**Compromis assumés.** Régression logistique plutôt qu'un modèle plus performant mais moins
explicable (cas à haut risque). Seuil bas (0,318) : précision faible (42 %), beaucoup de bons
payeurs refusés ; c'est le prix d'un rappel de 88 % avec une matrice 5:1. Le modèle garde les
attributs sensibles : les retirer n'améliore pas l'équité ici (les proxys comme le logement ou
l'emploi les reconstituent avec une AUC de 0,71 à 0,78) et empêche de la mesurer.

**Difficultés.** Le socle a été remis à niveau à partir des corrections officielles (reprise
traçable, PR #1 à #9), puis rejoué entièrement sur mon poste (WSL2, 12 Go de RAM pour un
cluster kind à 3 nœuds). La plupart des incidents (section 6) venaient de la charge du poste
ou d'évolutions des images amont : on les a diagnostiqués par les événements Kubernetes et les
journaux, puis corrigés dans le code plutôt que contournés à la main. Un rejeu répété a aussi
montré que la démo de dérive ×2 sortait des bornes du contrat de données : la gate a refusé
le lot, ce qui est le comportement voulu, et la démo utilise désormais ×1,6.

**Avec plus de temps.** Déploiement cloud automatisé par la CI (Workload Identity Federation,
Terraform), seuil de décision par groupe évalué avec le métier, CronJob batch planifié,
analyse canary automatique sur les métriques Prometheus avant promotion.

## Annexes

**Reproduire** : `git clone … && cd mlops-cours-2026 && cp .env.example .env && make up &&
make pf && uv sync && uv run dvc repro && uv run dvc push`.

**Vérifications** (`make check-m0` … `make check-m8` sur mon cluster) : 

| Lab | Vérifications | Lab | Vérifications |
|---|---|---|---|
| 0 — Socle | 19/19 | 5 — Serving KServe | 14/14 |
| 1 — Versioning | 18/18 | 6 — CI/CD/CT | 17/17 |
| 2 — Pipelines | 19/19 | 7 — Monitoring | 15/15 |
| 3 — Validation | 20/20 | 8 — Gouvernance | 22/29 |
| 4 — Packaging | 16/16 | Extension batch | e2e réussi |

Les 7 vérifications restantes du Lab 8 portent toutes sur l'image distroless, dont la base
`dhi.io/python:3.12-debian13` exige un compte Docker (identifiants `DHI_USERNAME`/`DHI_TOKEN`).

**ADR** : 0001 (seuil de décision), 0002 (scoring batch).
