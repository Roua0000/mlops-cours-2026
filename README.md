# Scoring de crédit — Roua Khmakhem (binôme avec @majdoub02)

Un modèle de risque de crédit (Statlog German Credit) mené du notebook à la production :
données versionnées, pipeline orchestré, gates de validation, service KServe avec canary,
CI/CD GitOps, monitoring, gouvernance, et scoring batch des fichiers de demandes.

## Organisation du binôme

Option B (deux repos coordonnés) :

- https://github.com/Roua0000/mlops-cours-2026 (ce repo, @Roua0000)
- https://github.com/majdoub02/mlops-cours-2026 (@majdoub02)
- Repo de référence pour le déploiement cloud : [À confirmer par le binôme]

Le socle (Labs 0 à 8) a été remis à niveau à partir des corrections officielles, de façon
traçable (commits « Reprise traçable de la correction officielle upstream/solution/mX »,
PR #1 à #9), puis rejoué et vérifié sur mon cluster kind (`make check-m0` … `make check-m8`).

## Projet en ligne

- URL : déploiement prévu, l'URL HTTPS sera ajoutée ici (procédure prête ci-dessous)
- Fournisseur : Google Cloud (crédit étudiant), service **Cloud Run**, région `europe-west1`
- Image : `ghcr.io/roua0000/mlops-cours-2026/scoring-api:<tag>`, publiée par la CI à chaque
  push sur `main` (`.github/workflows/ci.yml`) ; elle embarque le modèle ONNX `@champion`
  et répond sur `/health`, `/predict`, `/metadata`, `/docs` (port 8000).

Procédure de déploiement (console Google Cloud) : Cloud Run > Déployer un conteneur > URL de
l'image ci-dessus > port du conteneur 8000 > « Autoriser l'accès public » > Créer.
Équivalent en ligne de commande :

```bash
gcloud run deploy scoring-api --project mlops-scoring-credit --region europe-west1 \
  --image ghcr.io/roua0000/mlops-cours-2026/scoring-api:<tag> --port 8000 \
  --allow-unauthenticated --memory 512Mi --max-instances 2
```

Mise à jour du modèle : un nouveau `@champion` → export ONNX (`packaging/model/`) → push sur
`main` → la CI publie un nouveau tag → `gcloud run deploy … --image …:<nouveau tag>`.

## Démarrage rapide

```bash
git clone git@github.com:Roua0000/mlops-cours-2026.git && cd mlops-cours-2026
cp .env.example .env && make up && make pf
uv sync && uv run dvc repro && uv run dvc push
make kfp && uv run python -m pipelines.scoring_pipeline      # pipeline orchestré (Lab 2-3)
make kserve && kubectl apply -f serving/scoring-isvc-v1.yaml  # service en ligne (Lab 5)
curl -s -H "Host: $(kubectl get isvc scoring-model -n scoring -o jsonpath='{.status.url}' | cut -d/ -f3)" \
  localhost:30080/metadata
```

## Cas d'usage

Une banque décide d'accorder ou de refuser un crédit à la consommation. Le modèle estime la
probabilité qu'un demandeur soit un mauvais payeur ; au-dessus du seuil de décision, la
demande est refusée ou envoyée en revue. Cas **à haut risque** au sens de l'AI Act
(annexe III) : équité, explicabilité et traçabilité sont exigées
([reports/compliance-ai-act.md](reports/compliance-ai-act.md)).

## Données

1 000 demandes de crédit (UCI Statlog German Credit, CC BY 4.0), 7 variables numériques et
13 catégorielles. Cible `credit_risk`, classe positive `bad` (30 %). Attributs sensibles :
âge (`<25` / `>=25`), `personal_status`, `foreign_worker`. Coûts : faux négatif 5, faux
positif 1. Tout est décrit dans [dataset.yaml](dataset.yaml) ; fiche :
[docs/dataset-card.md](docs/dataset-card.md).

## Architecture

```text
download -> DVC (S3 SeaweedFS) -> validation GX -> prepare -> train -> evaluate -> gate -> MLflow @champion
   (KFP scoring-pipeline ; Airflow en comparaison)                                          |
                                                                                export ONNX |
GitHub Actions (lint, tests, image GHCR) -> commit GitOps -> Argo CD -> KServe (staging, prod canary)
Prometheus / Grafana / Alertmanager / Loki  <- métriques et journaux de l'API ; CronJob Evidently (drift)
Drift -> webhook -> pipeline de ré-entraînement (CT) -> gate -> @champion
Job Kubernetes scoring-batch (extension) : fichier S3 -> @champion -> prédictions + rejets sur S3
```

Décisions : [docs/adr/](docs/adr/README.md) — seuil de décision par la matrice de coûts
([ADR-0001](docs/adr/0001-seuil-de-decision-cout-metier.md)), scoring batch par Job
Kubernetes ([ADR-0002](docs/adr/0002-batch-scoring-job-kubernetes.md)).

## Modèle et résultats

Régression logistique (`C = 0.1`, `class_weight = balanced`), champion version 9.
Sur le jeu de test (200 demandes, [reports/metrics.json](reports/metrics.json)) :

| ROC AUC (primaire, gate 0,70) | Rappel `bad` | Précision `bad` | Seuil | Coût métier |
|---|---|---|---|---|
| 0,809 | 0,883 | 0,421 | 0,318 | 108 |

Model card : [model-card/model-card.md](model-card/model-card.md) ; équité :
[reports/fairness_baseline.txt](reports/fairness_baseline.txt) ; explicabilité SHAP :
[reports/explanations_local.md](reports/explanations_local.md).

## Extensions

| Membre | Extension | Branche / PR |
|---|---|---|
| @Roua0000 | `batch-scoring` ★★ — scoring batch par Job Kubernetes ([batch/README.md](batch/README.md)) | `ext/batch-scoring` |
| @majdoub02 | [À compléter] | dans son repo |

## Équipe

- Roua Khmakhem — [@Roua0000](https://github.com/Roua0000)
- [À compléter : nom du binôme] — [@majdoub02](https://github.com/majdoub02)

## Livrables

- Rapport numérique : [docs/rapport.pdf](docs/rapport.pdf) (plan : [docs/rapport-technique.md](docs/rapport-technique.md))
- Poster A1 : [docs/poster.pdf](docs/poster.pdf)
- Journal de bord : [docs/journal.md](docs/journal.md)
- Énoncés des labs et du mini-projet : [labs/](labs/README.md)
