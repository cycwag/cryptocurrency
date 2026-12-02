$ErrorActionPreference = 'Stop'

Write-Host "=== [1/5] Applying Terraform Infrastructure ===" -ForegroundColor Cyan
Set-Location -LiteralPath "terraform"
terraform init
terraform apply -auto-approve
Set-Location -LiteralPath ".."

Write-Host "=== [2/5] Updating Kubeconfig ===" -ForegroundColor Cyan
& aws eks update-kubeconfig --region us-east-1 --name currency-cluster

Write-Host "=== [3/5] Deploying Secrets & Monitoring Stack ===" -ForegroundColor Cyan
& kubectl apply -f k8s/monitoring-secret.yaml
& helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
& helm repo update
& helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -f k8s/monitoring-values.yaml

Write-Host "=== [4/5] Deploying Crypto Tracker App ===" -ForegroundColor Cyan
& kubectl apply -f k8s/app-deployment.yaml
& kubectl apply -f k8s/servicemonitor.yaml

Write-Host "=== [5/5] Waiting for App & Starting Port-Forward (5000) ===" -ForegroundColor Cyan
& kubectl rollout status deployment/currency-tracker --timeout=180s
Write-Host "=== Deployment Finished! Opening http://localhost:5000 (Ctrl+C to stop) ===" -ForegroundColor Green
& kubectl port-forward svc/currency-tracker 5000:80
