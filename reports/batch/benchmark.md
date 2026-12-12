# Benchmark du scoring batch — modèle v13

Fichier : 20000 lignes (200 lignes de test × 100, avec remise).
Mesuré sur le poste de @Roua0000 (WSL2, 12 Go de RAM, cluster kind actif en parallèle), 2026-12-12.

| Morceau (lignes) | Lignes | Durée (s) | Lignes/s |
|---|---|---|---|
| 1000 | 20000 | 6.37 | 3139.6 |
| 10000 | 20000 | 9.488 | 2107.9 |
| 50000 | 20000 | 3.625 | 5516.8 |
