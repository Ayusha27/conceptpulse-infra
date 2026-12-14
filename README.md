# conceptpulse-infra
Infrastructure-as-Code, Docker Compose orchestration, Terraform AWS provisioning, serverless Lambda watchdog, and Prometheus/Grafana observability stack for ConceptPulse.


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
