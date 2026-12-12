<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><title>Poster — Scoring de crédit MLOps</title>
<style>
@page { size: 594mm 841mm; margin: 0; }
* { box-sizing: border-box; }
body { margin: 0; width: 594mm; height: 841mm; overflow: hidden; font-family: "DejaVu Sans", Arial, sans-serif; color: #172033; background: #f4f6fa; }
.top { background: #12305a; color: #fff; padding: 16mm 22mm 12mm; }
.top h1 { font-size: 74pt; margin: 0 0 6mm; line-height: 1.02; letter-spacing: -1pt; }
.top .sub { font-size: 30pt; color: #9fd3dc; }
.top .who { font-size: 24pt; margin-top: 8mm; color: #dfe7f2; }
.grid { zoom: 0.95; display: grid; grid-template-columns: 1fr 1fr; gap: 8mm; padding: 9mm 16mm 0; }
.card { background: #fff; border-radius: 6mm; padding: 7mm 9mm; box-shadow: 0 1mm 2mm rgba(0,0,0,.08); }
.card h2 { font-size: 36pt; margin: 0 0 4mm; color: #12305a; border-left: 4mm solid #2a9aa8; padding-left: 4mm; }
.card p, .card li { font-size: 22.5pt; line-height: 1.35; margin: 2mm 0; }
.full { grid-column: 1 / 3; }
.kpis { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6mm; }
.kpi { background: #eaf4f6; border-radius: 4mm; padding: 6mm; text-align: center; }
.kpi b { display: block; font-size: 50pt; white-space: nowrap; color: #12305a; }
.kpi span { font-size: 21pt; color: #355; }
.arch { display: flex; flex-wrap: wrap; gap: 4mm; align-items: center; justify-content: center; }
.box { background: #12305a; color: #fff; border-radius: 3mm; padding: 4mm 5mm; font-size: 22pt; text-align: center; }
.box.t { background: #2a9aa8; }
.box.g { background: #e7a33e; color: #1b1b1b; }
.arr { font-size: 34pt; color: #2a9aa8; }
table { width: 100%; border-collapse: collapse; font-size: 23pt; }
th, td { border-bottom: 1px solid #d6dde7; padding: 2.5mm 3mm; text-align: left; }
th { background: #eef2f8; }
.cost { display: grid; grid-template-columns: 1fr 1fr; gap: 4mm; font-size: 23pt; }
.cost div { background: #fbeee6; padding: 4mm; border-radius: 3mm; }
.qr { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8mm; text-align: center; }
.qr img { width: 75mm; height: 75mm; image-rendering: pixelated; border: 2mm solid #fff; }
.qr .lbl { font-size: 25pt; font-weight: bold; margin-top: 2mm; }
.qr .url { font-size: 17pt; word-break: break-all; color: #334; }
.qr .ph { width: 75mm; height: 75mm; margin: auto; border: 1mm dashed #889; display: flex; align-items: center; justify-content: center; font-size: 16pt; color: #667; }
.foot { text-align: center; font-size: 19pt; color: #556; padding: 6mm; }
</style></head><body>
<div class="top">
  <h1>Scoring de crédit :<br>du notebook à la production</h1>
  <div class="sub">Mini-projet MLOps · ITBS Nabeul · Cycle ingénieur · 2026</div>
  <div class="who">Roua Khmakhem (@Roua0000) · binôme : @majdoub02 · option B (deux repos coordonnés)</div>
</div>
<div class="grid">
  <div class="card">
    <h2>Le problème</h2>
    <p>Accorder ou refuser un crédit à la consommation. Le modèle estime la probabilité qu'un demandeur soit un <b>mauvais payeur</b>.</p>
    <p>Données : <b>Statlog German Credit</b> (UCI), 1 000 demandes, 20 variables, 30 % de mauvais payeurs. Cas <b>à haut risque</b> (AI Act, annexe III).</p>
    <div class="cost"><div>Faux négatif<br>(crédit à un mauvais payeur)<br><b>coût 5</b></div><div>Faux positif<br>(bon payeur refusé)<br><b>coût 1</b></div></div>
  </div>
  <div class="card">
    <h2>Résultats</h2>
    <div class="kpis">
      <div class="kpi"><b>0,809</b><span>ROC AUC<br>(gate 0,70)</span></div>
      <div class="kpi"><b>88 %</b><span>mauvais payeurs<br>détectés</span></div>
      <div class="kpi"><b>0,318</b><span>seuil fixé par<br>les coûts 5:1</span></div>
      <div class="kpi"><b>509 s</b><span>dérive → prod<br>sans intervention</span></div>
    </div>
    <p style="margin-top:5mm">API : <b>P95 = 200 ms</b> à 362 req/s (100 utilisateurs, 0 % d'erreur). Régression logistique : explicable, auditable.</p>
  </div>
  <div class="card full">
    <h2>Architecture de bout en bout</h2>
    <div class="arch">
      <div class="box">Données<br>DVC · S3</div><div class="arr">→</div>
      <div class="box t">Gate données<br>Great Expectations</div><div class="arr">→</div>
      <div class="box">Pipeline KFP<br>train · evaluate</div><div class="arr">→</div>
      <div class="box t">Gate modèle<br>AUC ≥ 0,70</div><div class="arr">→</div>
      <div class="box">MLflow<br>@champion</div><div class="arr">→</div>
      <div class="box">ONNX + FastAPI<br>image ghcr.io</div>
    </div>
    <div class="arch" style="margin-top:6mm">
      <div class="box">git push<br>GitHub Actions</div><div class="arr">→</div>
      <div class="box">Argo CD<br>GitOps</div><div class="arr">→</div>
      <div class="box">KServe<br>canary 10 % → 100 %</div><div class="arr">→</div>
      <div class="box t">Prometheus · Grafana<br>Loki · alertes</div><div class="arr">→</div>
      <div class="box t">Evidently<br>dérive (PSI)</div><div class="arr">→</div>
      <div class="box">webhook CT<br>ré-entraînement</div>
    </div>
    <div class="arch" style="margin-top:6mm">
      <div class="box g">Extension : Job Kubernetes de scoring batch (fichier S3 → @champion → prédictions + rejets)</div>
      <div class="box g">Déploiement cloud : Google Cloud Run (HTTPS)</div>
    </div>
  </div>
  <div class="card">
    <h2>Équité (Fairlearn)</h2>
    {{FAIRNESS_TABLE}}
    <p>Retirer l'attribut ne suffit pas : des proxys (logement, emploi) le reconstituent (AUC 0,71 à 0,78). On le garde pour <b>mesurer</b> et <b>surveiller</b> par groupe.</p>
  </div>
  <div class="card">
    <h2>Gouvernance et sécurité</h2>
    <ul>
      <li>Trivy : <b>0 vulnérabilité critique</b> dans l'image</li>
      <li>ModelScan : pickle malveillant détecté, on ne sert que l'ONNX</li>
      <li>SHAP : explications globales et par demande</li>
      <li>Model card, ServiceAccount minimal, secrets hors Git</li>
      <li>Mise en prod = un commit relu (contrôle humain)</li>
    </ul>
  </div>
  <div class="card">
    <h2>Extension : scoring batch ★★</h2>
    <p>Roua Khmakhem · <code>ext/batch-scoring</code></p>
    <ul>
      <li>Job Kubernetes : fichier sur S3 → <b>@champion</b> → prédictions + rejets sur S3</li>
      <li>Validation ligne à ligne avec le contrat GX du Lab 3</li>
      <li><b>50/50 décisions identiques</b> à l'API KServe</li>
      <li>Rejeu identique · 2 100 à 5 500 lignes/s</li>
      <li>Métriques au Pushgateway</li>
    </ul>
  </div>
  <div class="card">
    <h2>Extension du binôme</h2>
    <p>{{EXT_BINOME_POSTER}}</p>
  </div>
  <div class="card full">
    <h2>Essayer et lire le code</h2>
    <div class="qr">
      <div>{{QR_PROJET}}<div class="lbl">API en ligne (/docs)</div><div class="url">{{CLOUD_URL_DOCS}}</div></div>
      <div><img src="qr-repo.png"><div class="lbl">Repo de Roua</div><div class="url">github.com/Roua0000/mlops-cours-2026</div></div>
      <div><img src="qr-repo-2.png"><div class="lbl">Repo du binôme</div><div class="url">github.com/majdoub02/mlops-cours-2026</div></div>
    </div>
  </div>
</div>
<div class="foot">DVC · MLflow · Kubeflow Pipelines · KServe · GitHub Actions · Argo CD · Prometheus · Grafana · Loki · Evidently · Fairlearn · SHAP · Google Cloud Run</div>
</body></html>
