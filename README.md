# conceptpulse-infra
Infrastructure-as-Code, Docker Compose orchestration, Terraform AWS provisioning, serverless Lambda watchdog, and Prometheus/Grafana observability stack for ConceptPulse.

## Live Demo & Monitoring URLs
* **Main Application (Split View / Instructor / Student):** http://13.126.237.55
* **Dedicated Student View (Role-Locked):** http://13.126.237.55/?role=student
* **Prometheus Targets:** http://13.126.237.55:9090/targets
* **Grafana Dashboards:** http://13.126.237.55:3000

## Project Repositories
* **Frontend (React + TypeScript + Nginx):** https://github.com/Ayusha27/conceptpulse-frontend
* **Backend (FastAPI + Redis + PostgreSQL):** https://github.com/Ayusha27/conceptpulse-backend
* **Infrastructure (Terraform + Docker Compose + K8s):** https://github.com/Ayusha27/conceptpulse-infra

## Connect With Me
* **GitHub:** https://github.com/Ayusha27

# ConceptPulse — Cloud Infrastructure & Observability

## System Architecture

```mermaid
flowchart TB
    subgraph GitHub["GitHub (CI/CD)"]
        Repos["conceptpulse-frontend | backend | infra"]
        Actions["GitHub Actions (appleboy/ssh-action)"]
        Repos -->|git push to main| Actions
    end

    subgraph AWS["AWS Cloud (ap-south-1 / Mumbai)"]
        subgraph EC2["Amazon EC2 (t3.micro | Ubuntu 22.04 | 20GB EBS)"]
            Nginx["Nginx / React Frontend (:80)"]
            FastAPI["FastAPI Backend"]
            Redis["Redis Cache"]
            Postgres["PostgreSQL DB"]
            Prom["Prometheus (:9090)"]
            Grafana["Grafana (:3000)"]

            Nginx -->|/api/*| FastAPI
            FastAPI <--> Redis
            FastAPI --> Postgres
            Prom --> Grafana
        end

        EB["Amazon EventBridge (Every 5 mins)"]
        Lambda["AWS Lambda (conceptpulse-health-watchdog)"]
        S3["Amazon S3 (conceptpulse-archives-ad29a244)"]
        CW["Amazon CloudWatch (Logs & CPU >80% Alarm)"]

        Actions -->|SSH Deploy| EC2
        EB -->|Triggers| Lambda
        Lambda -->|GET /api/health & /api/state| Nginx
        Lambda -->|Saves JSON on >25% Confusion| S3
        Lambda --> CW
        EC2 --> CW
    end
```
