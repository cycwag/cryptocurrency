# Crypto Observability Stack & DevSecOps on AWS EKS

[![DevSecOps CI/CD Pipeline](https://github.com/cycwag/cryptocurrency/actions/workflows/ci-cd.yaml/badge.svg)](https://github.com/cycwag/cryptocurrency/actions/workflows/ci-cd.yaml)
![Kubernetes](https://img.shields.io/badge/Kubernetes-EKS_v1.34-326CE5?logo=kubernetes&logoColor=white)
![Terraform](https://img.shields.io/badge/IaC-Terraform_v1.5+-844FBA?logo=terraform&logoColor=white)
![Prometheus](https://img.shields.io/badge/Monitoring-Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Visualization-Grafana_Cloud-F46800?logo=grafana&logoColor=white)
![Docker](https://img.shields.io/badge/Container-Docker_Hub-2496ED?logo=docker&logoColor=white)

Project end-to-end implementasi **Automated DevSecOps Pipeline** dan **Cloud-Native Observability Stack (Prometheus, Grafana Cloud, Alertmanager)** di atas **Amazon EKS (Kubernetes)** untuk memonitor aplikasi microservice crypto price tracker kustom dengan manajemen budget ketat.

---

## 1. Tujuan & Constraint Project

- **Tujuan**: Mempelajari deployment dan pengelolaan observability stack tingkat industri (Prometheus Operator, Grafana, Alertmanager) pada cluster Kubernetes (EKS), memonitor metrik custom dari aplikasi microservice buatan sendiri, dan memicu alerting otomatis saat terjadi simulasi kegagalan (*failure simulation*).
- **Budget**: Total Rp 200.000 (~$12 USD).
- **Pola Pemakaian**: ~1 jam/sesi belajar. Infrastruktur di-destroy setiap kali sesi selesai agar tidak ada tagihan saat tidak digunakan.
- **Biaya per Sesi**:
  - EKS Control Plane: ~$0.10/jam
  - 1x EC2 `t3.small` Spot Instance: ~$0.016/jam
  - AWS NAT Gateway: ~$0.045/jam
  - **Total**: ~**$0.16/jam (± Rp 2.500/jam)**. Budget Rp 200rb mencukupi hingga ~80 sesi belajar.
- **Keputusan Arsitektur Kunci**:
  - **AWS EKS** (bukan Minikube/k3s lokal) untuk mendapatkan *real-world cloud experience*.
  - **Spot Instance** untuk worker node guna menghemat biaya komputasi hingga 70-90%.
  - **Remote Write ke Grafana Cloud** (Free Tier): Data histori dan dashboard tersimpan permanen di cloud tanpa perlu persistent volume EBS berbayar di AWS, sehingga data tidak hilang saat cluster EKS di-destroy.

---

## 2. Arsitektur Sistem

```text
[Internet / CoinGecko API]
           ▲
           │ (Fetch harga tiap 30s)
[AWS VPC: Private Subnet]
  └─ EKS Worker Node (t3.small Spot)
       ├─ Pod: currency-tracker (Python Flask + Gunicorn)
       │    ├─ Expose /metrics (Prometheus Client)
       │    ├─ Expose /health (Liveness & Readiness Probes)
       │    └─ Endpoint /fail & /toggle-fail (Failure Simulation)
       │
       ├─ Kubernetes Service (ClusterIP:80 -> Pod:5000)
       ├─ ServiceMonitor (Scrape /metrics tiap 15s)
       │
       └─ Prometheus Agent (kube-prometheus-stack)
            │
            ▼ (Remote Write TLS)
[Grafana Cloud (External)]
  ├─ Hosted Prometheus TSDB (14 days retention)
  ├─ 6 Panel Observability Dashboard
  └─ Alerting Rule -> Email Notification ([FIRING] & [RESOLVED])
```

---

## 3. Automated DevSecOps CI/CD Pipeline

Pipeline otomatis berbasis **GitHub Actions** (`.github/workflows/ci-cd.yaml`) mengimplementasikan *security shift-left* sebelum image container dirilis ke registry:

```mermaid
flowchart TD
    A["Push / PR to main"] --> B["Job 1: Code & Secret Security"]
    A --> C["Job 2: IaC & Manifest Security"]
    
    subgraph Job1 ["Job 1: Code & Secret Security"]
        B1["Gitleaks: Secret Leak Scan"]
        B2["Bandit: Python SAST Scan"]
    end
    
    subgraph Job2 ["Job 2: IaC Security"]
        C1["Trivy: K8s & Terraform Config Scan"]
    end
    
    B --> D{"Security Gates Passed?"}
    C --> D
    
    subgraph Job3 ["Job 3: Container Build & Delivery"]
        D -->|"Yes"| E["Docker Build: Test Image"]
        E --> F["Trivy: Container CVE Vulnerability Scan"]
        F --> G{"CVE HIGH/CRITICAL = 0?"}
        G -->|"Pass"| H["Docker Hub Push: :latest & :sha"]
    end
```

### Security Gates & Layer Pertahanan:
1. **Secret Detection (Gitleaks)**: Memindai seluruh riwayat commit dari kebocoran credential (API key, AWS access key, Grafana cloud token).
2. **SAST Code Scanning (Bandit)**: Memindai codebase Python (`app/main.py`) terhadap celah keamanan (CWE/OWASP).
3. **IaC & Manifest Misconfiguration (Trivy Config)**: Memindai manifest Kubernetes (`k8s/`) dan Terraform (`terraform/`) untuk mendeteksi *insecure configurations* (root user, missing resource limits, privilege escalation).
4. **Container Image CVE Scanning (Trivy Container)**: Memindai OS base image (`python:3.12-slim`) dan dependencies terhadap CVE severity `HIGH` & `CRITICAL`.
5. **Dual-Tagging Delivery**: Push ke Docker Hub dengan tag `:latest` (kemudahan deploy) dan `:${{ github.sha }}` (auditability & rollback traceability).

---

## 4. Struktur Repository

```text
currency/
├── .github/
│   └── workflows/
│       └── ci-cd.yaml          # DevSecOps Pipeline (Gitleaks, Bandit, Trivy, Docker Hub)
├── terraform/                  # Infrastruktur AWS (IaC)
│   ├── provider.tf             # AWS Provider (~> 5.0)
│   ├── backend.tf              # Local state
│   ├── variables.tf            # Region (us-east-1), cluster name, instance type, allowed_ip
│   ├── vpc.tf                  # VPC, 2 Public & 2 Private Subnets, IGW, NAT Gateway, Route Tables
│   ├── eks.tf                  # EKS v1.34 Control Plane & Managed Node Group (SPOT t3.small)
│   └── outputs.tf              # Cluster endpoint & credentials output
│
├── k8s/                        # Manifest Kubernetes & Monitoring
│   ├── app-deployment.yaml     # Deployment (non-root UID 1000, read-only rootfs + emptyDir /tmp, probes) & Service
│   ├── servicemonitor.yaml     # Custom Resource Definition (CRD) Prometheus Operator untuk scrape /metrics
│   ├── monitoring-secret.yaml  # Kredensial Grafana Cloud (Instance ID & API Token) - Masuk .gitignore
│   └── monitoring-values.yaml  # Helm values: disable Grafana lokal, limit resource, remote_write config
│
├── app/                        # Aplikasi Crypto Price Tracker
│   ├── main.py                 # Backend Flask + prometheus_client + CoinGecko fetch loop
│   ├── requirements.txt        # Flask, requests, prometheus_client, gunicorn
│   ├── Dockerfile              # Python 3.12-slim, non-root appuser, Gunicorn single-worker
│   ├── templates/
│   │   ├── index.html          # Watchlist table 6 koin (Stockbit Dark Terminal UI)
│   │   └── coin.html           # Detail halaman koin + Chart.js histori harga 24h
│   └── static/
│       └── style.css           # Styling terminal dark (green-up, red-down, Inter typography)
│
├── scripts/                    # Skrip Automasi Sesi Belajar
│   ├── start.ps1               # Terraform apply -> Update kubeconfig -> Helm install -> Deploy app
│   └── stop.ps1                # Cleanup K8s resources -> Terraform destroy
│
├── .gitignore                  # Melindungi state file Terraform dan API token rahasia
├── .trivyignore                # Whitelist CVE OS tanpa upstream fix
└── README.md                   # Dokumentasi lengkap project
```

---

## 5. Custom Metrics & Observability Dashboard (CIA Triad)

Aplikasi mengekspos metrik Prometheus standar industri di endpoint `/metrics`:
- `crypto_price_usd{symbol="BTC|ETH|SOL|DOGE|XRP|LINK"}` (Gauge): Harga terkini koin crypto.
- `price_fetch_total{status="success|error"}` (Counter): Jumlah percobaan fetch ke CoinGecko upstream.
- `price_fetch_latency_seconds` (Gauge): Durasi respons request ke API upstream.

### Dashboard 6 Panel di Grafana Cloud:
1. **Bitcoin Price / Crypto Prices** (Time Series): Grafik pergerakan harga real-time.
2. **Network Throughput** (Time Series): Trafik masuk (*Inbound Rx*) dan keluar (*Outbound Tx*) container dalam `Bytes/sec`.
3. **Network Packet Drops** (Stat): Indikator lampu hijau (`0 drop`) atau merah jika terjadi degradasi jaringan.
4. **API Fetch Rate (Req/s)** (Time Series): Laju request `success` (hijau) vs `error` (merah).
5. **Upstream Latency** (Gauge Speedometer): Waktu respons API upstream (<1s Hijau, 1-3s Kuning, >3s Merah).
6. **Pod CPU & Memory Usage** (Time Series / Gauge): Utilisasi sumber daya pod terhadap batas limit (CPU 250m, RAM 500MiB) untuk mencegah crash *OOMKilled*.

### Keamanan & Observability Berbasis CIA Triad:
* **Integrity (Data Feed Anomaly)**: Deteksi anomali lonjakan harga ekstrem atau *poisoned data feed* menggunakan Z-Score PromQL.
* **Availability (Pod Health & Restarts)**: Deteksi *CrashLoopBackOff* atau lonjakan restart container secara instan (`increase(kube_pod_container_status_restarts_total[5m]) > 0`).
* **Confidentiality / Probing (Access Anomalies)**: Monitoring laju respon HTTP non-standar / unauthorized untuk mendeteksi upaya penyerangan atau scanning unauthorized endpoint.

---

## 6. Cara Menjalankan

### Prasyarat
- AWS CLI terkonfigurasi dengan akses Administrator (`aws configure`).
- Terraform (>= 1.5.0), Kubectl, Helm, dan Docker Desktop terinstall di laptop.
- Akun gratis di [Grafana Cloud](https://grafana.com) untuk mendapatkan:
  - Remote Write Endpoint URL
  - Prometheus Instance ID (`username`)
  - Access Policy Token (`password`)

### Memulai Sesi Belajar
1. Isi kredensial Grafana Cloud pada `k8s/monitoring-secret.yaml` dan `k8s/monitoring-values.yaml`.
2. Jalankan skrip startup otomatis dari root project:
   ```powershell
   .\scripts\start.ps1
   ```
   *(Proses memakan waktu ~12–15 menit untuk provisioning infrastruktur AWS dan mendeploy monitoring stack).*
3. Untuk mengakses tampilan web aplikasi di laptop:
   ```powershell
   kubectl port-forward svc/currency-tracker 5000:80
   ```
   Buka browser di `http://localhost:5000`.
4. Buka Grafana Cloud untuk melihat dashboard dan grafik real-time.

### Menguji Failure & Alerting
1. Di web aplikasi (`http://localhost:5000`), klik tombol **`Fail ON`**.
2. Di Grafana Cloud, amati panel **API Fetch Rate**: garis `success` turun ke 0 dan garis `error` melonjak naik.
3. Alert rule `CryptoFetchFailed` akan berubah status dari `Normal` -> `Pending` -> `Firing`.
4. Notifikasi email alarm otomatis masuk ke inbox Gmail Anda.
5. Klik **`Fail OFF`** untuk memulihkan aplikasi kembali normal.

### Mengakhiri Sesi Belajar (Wajib Menghindari Tagihan AWS)
Begitu sesi belajar selesai, selalu jalankan skrip cleanup untuk menghapus seluruh resource cloud:
```powershell
.\scripts\stop.ps1
```
*(Menghapus resource K8s, memutus ELB/ENI, lalu menjalankan `terraform destroy` hingga VPC dan NAT Gateway terhapus bersih).*
Semua dashboard dan data histori tetap tersimpan permanen di Grafana Cloud.
