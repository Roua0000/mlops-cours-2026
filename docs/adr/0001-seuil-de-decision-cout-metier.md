# ADR-0001 — Fixer le seuil de décision par la matrice de coûts, pas à 0,5

- **Statut :** proposé
- **Date :** 2026-12-12
- **Auteur(s) :** @Roua0000
- **Relu par :** @majdoub02
- **Périmètre :** socle (Labs 1, 4 et 5)
- **Liens :** [dataset.yaml](../../dataset.yaml) (`cost_matrix`, `metrics`), [reports/metrics.json](../../reports/metrics.json), [model card](../../model-card/model-card.md)

## Contexte

Le modèle produit une probabilité de défaut (`credit_risk = bad`). Pour la banque, accorder un
crédit à un mauvais payeur (faux négatif) coûte **5**, refuser un bon payeur (faux positif)
coûte **1** (`dataset.yaml`). La classe positive ne représente que 30 % des demandes, et la
régression logistique est entraînée avec `class_weight: balanced` (`params.yaml`), ce qui
gonfle ses probabilités. Le seuil choisi détermine directement le coût métier, le taux de
refus et l'équité entre groupes (Lab 8). Il doit être le même dans l'API, le canary, le
monitoring et le scoring batch.

## Options envisagées

| Option | Avantages | Inconvénients |
|---|---|---|
| Seuil 0,5 (défaut scikit-learn) | Simple, aucune justification à donner | Ignore l'asymétrie 5:1 : trop de mauvais payeurs acceptés |
| Seuil théorique C_FP / (C_FP + C_FN) = 1/6 | Optimal pour des probabilités calibrées | Faux ici : les poids de classes décalent les probabilités |
| **Seuil corrigé des poids de classes, calculé à l'entraînement et loggé dans MLflow** | Optimal pour le modèle réellement entraîné ; une seule source (param `decision_threshold` du run) | Doit être recalculé à chaque ré-entraînement (automatique) |

## Décision

Nous décidons « refus » dès que `p ≥ C_FP·k / (C_FP·k + C_FN)`, avec `k` = rapport des poids
de classes (≈ 2,33 pour 70/30). Pour le champion actuel (version 9), cela donne
**0,3182**. Le seuil est loggé comme param `decision_threshold` du run MLflow, copié dans
`packaging/model/metadata.json` à l'export ONNX, puis lu par l'API et par le scoring batch.
La promotion reste conditionnée à la métrique primaire (ROC AUC ≥ 0,70, `dataset.yaml`).

Résultat sur le jeu de test (200 demandes, `reports/metrics.json`) : ROC AUC **0,809**,
rappel **0,883** (7 mauvais payeurs acceptés sur 60), coût métier **108**.

## Conséquences

- **Positives :** on minimise le coût réel pour la banque ; seuil identique partout car lu
  à une seule source ; check-m5 vérifie que le seuil servi est celui du champion.
- **Négatives / dette acceptée :** plus de refus de bons payeurs (73 faux positifs sur 140),
  donc une précision faible (0,42) ; à surveiller par groupe sensible (Lab 8). On rouvrira
  la décision si la matrice de coûts change ou si l'écart de taux de refus entre groupes
  dépasse le seuil d'équité retenu.
- **Vérification :** `make check-m5` (seuil servi = `decision_threshold` du champion),
  `make check-m8` (équité), métrique `ml_predictions_total{outcome}` dans Grafana.
