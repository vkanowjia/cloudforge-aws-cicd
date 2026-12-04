# CloudForge

![CI-CD](https://github.com/vkanowjia/cloudforge-aws-cicd/actions/workflows/ci.yml/badge.svg)

Automated CI/CD platform on AWS. A `git push` to `main` lints, tests, scans, builds and deploys a containerized Flask app to EC2. All infrastructure is defined in Terraform.

**Live demo:** http://13.126.148.198 (may be offline to save cost)

## Architecture

```mermaid
flowchart LR
  Dev["Developer"] -->|git push| GH["GitHub"]
  GH --> CI["GitHub Actions: flake8, pytest, Docker build, Trivy"]
  CI -->|OIDC, no stored keys| Role["IAM role"]
  CI -->|push image| ECR["Amazon ECR"]
  CI -->|SSM Run Command| EC2["EC2 + Docker"]
  ECR -->|pull image| EC2
  EC2 --> CW["CloudWatch alarms"]
  CW --> SNS["SNS email alerts"]
  User["Browser"] -->|HTTP 80| EC2
```

## Tech stack

AWS (EC2, ECR, VPC, IAM, SSM, CloudWatch, SNS, S3, Elastic IP), Terraform, Docker, GitHub Actions, Trivy, Python/Flask

## Pipeline

1. **build-and-test:** flake8 lint, pytest, Docker build, Trivy scan (fails on unfixed CRITICAL vulnerabilities)
2. **deploy** (only on push to `main`): OIDC login to AWS, push image to ECR tagged with the commit SHA, deploy to EC2 through SSM, health check on `/health`

## Key design choices

- **No stored AWS keys:** GitHub authenticates through OIDC. The role trusts only this repository and the `main` branch.
- **No SSH:** port 22 is closed. The server is managed with SSM Session Manager.
- **Least-privilege IAM:** the pipeline can push to one ECR repository and send commands to one instance.
- **Traceable releases:** every image is tagged with its commit SHA, so any version can be redeployed.
- **Remote Terraform state:** stored in a private, versioned S3 bucket with native locking.
- **Monitoring:** CloudWatch alarms for CPU and status checks send email alerts through SNS.
- **Fixed address:** an Elastic IP keeps the URL stable across restarts.

## Troubleshooting story

The deploy job failed with `Not authorized to perform sts:AssumeRoleWithWebIdentity`. I decoded the OIDC token inside the pipeline and found that GitHub's `sub` claim now includes numeric owner and repository IDs. I updated the IAM trust policy to match, keeping it locked to this repository and branch.

## Repository layout

- `app/` Flask app, tests, Dockerfile
- `terraform/` VPC, EC2, ECR, IAM, OIDC, monitoring, Elastic IP, S3 backend
- `.github/workflows/ci.yml` CI/CD pipeline

## Run it yourself

1. Create an S3 bucket for state and edit `terraform/backend.tf`.
2. Create `terraform/terraform.tfvars` with `alert_email = "you@example.com"`.
3. Run `terraform init` and `terraform apply` inside `terraform/`.
4. Update `INSTANCE_ID` and `APP_URL` in `ci.yml` from the Terraform outputs.
5. Push to `main` and watch the Actions tab.

## Cost

Runs on a t3.micro covered by AWS free plan credits. A budget alert is set, and `terraform destroy` removes everything.

## Next improvements

Application Load Balancer with Auto Scaling, ECS or EKS, blue-green deployments, Prometheus and Grafana.

## More

See [INTERVIEW_GUIDE.md](INTERVIEW_GUIDE.md) for the architecture diagrams and interview questions.

