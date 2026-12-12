# ADR-0002 — Scorer les fichiers de demandes avec un Job Kubernetes plutôt qu'avec l'API

- **Statut :** proposé
- **Date :** 2026-12-12
- **Auteur(s) :** @Roua0000
- **Relu par :** @majdoub02
- **Périmètre :** extension ext/batch-scoring
- **Liens :** PR `ext/batch-scoring`, [batch/](../../batch/), [rapport de débit](../../reports/batch/benchmark.md)

## Contexte

Une banque ne score pas seulement les demandes une par une au guichet : elle re-score aussi
des fichiers entiers (toutes les demandes du jour, un portefeuille à revoir après un
changement de modèle). Il faut scorer un fichier de N lignes avec le **même** modèle
(`scoring-model@champion`), le **même** seuil de décision (5 × coût d'un faux négatif) et le
**même** contrat de données (Lab 3) que l'API en ligne, sans perturber sa latence. Contraintes :
cluster kind sur un portable (≈ 12 Go de RAM), aucune ligne perdue, lignes invalides
isolées, résultat rejouable et métriques visibles dans la stack du Lab 7.

## Options envisagées

| Option | Avantages | Inconvénients |
|---|---|---|
| A. Appeler l'API `/predict` ligne à ligne (ou par paquets) | Rien à construire ; même code ONNX que la prod | Charge la prod (autoscaling KServe, latence des clients en ligne) ; débit limité par le réseau et `MAX_BATCH` ; pas de fichier de rejets ni de reprise |
| B. **Job Kubernetes** (image du pipeline + `batch/score_batch.py`) | Isolé de la prod ; lecture par morceaux = mémoire bornée ; même image et mêmes versions que l'entraînement ; `kubectl create job` ou CronJob pour planifier | Une image et un manifest de plus à maintenir ; le modèle est rechargé depuis MLflow à chaque run |
| C. Composant KFP dans un pipeline | Traçabilité KFP, enchaînable après l'entraînement | Plus lourd à lancer pour un simple fichier ; l'UI KFP n'apporte rien au scoring seul |

## Décision

Nous utilisons **un Job Kubernetes** (option B). Il charge `models:/scoring-model@champion`
et le seuil `decision_threshold` du run, lit le CSV sur S3 par morceaux, applique les règles
de la suite Great Expectations versionnée (`gx/expectations/scoring_contract.json`) ligne par
ligne et écrit `predictions.csv`, `rejects.csv` et `summary.json` sur S3. Les métriques
(durée, lignes/s, rejets) partent au Pushgateway du Lab 7.

Raison principale : le batch ne doit pas consommer la capacité de l'API en ligne, et le
chargement par morceaux tient un fichier 100 fois plus gros sans changer la mémoire du pod
(débit mesuré : `reports/batch/benchmark.md`). Le code est écrit pour qu'un composant KFP
(option C) puisse appeler la même fonction `run()` plus tard.

## Conséquences

- **Positives :** prod non perturbée ; chaque ligne d'entrée est soit scorée soit rejetée
  avec sa raison (contrôle `rows_in = rows_scored + rows_rejected`) ; rejeu identique avec
  un horodatage figé ; rien d'écrit en dur (colonnes, cible, bornes viennent de
  `dataset.yaml` et de gx/).
- **Négatives / dette acceptée :** le batch utilise le pipeline scikit-learn (MLflow) et
  l'API le graphe ONNX : une conversion ONNX infidèle créerait un écart. On le surveille
  par le test de cohérence ; on rouvrira la décision si l'écart dépasse 1e-4 ou si le
  volume dépasse ce qu'un pod traite en moins de 10 minutes (passage à un Job parallèle
  par partitions).
- **Vérification :** `uv run pytest tests/test_batch_scoring.py` (CI), `bash batch/e2e.sh`
  (démo sur le cluster : dépôt, Job, rejeu, cohérence avec KServe, Pushgateway, débit ×100).
