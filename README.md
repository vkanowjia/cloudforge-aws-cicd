# cloudforge-aws-cicd
CloudForge: Automated CI/CD Platform on AWS
# CloudForge

![CI-CD](https://github.com/vkanowjia/cloudforge-aws-cicd/actions/workflows/ci.yml/badge.svg)

Automated CI/CD platform on AWS. A `git push` to `main` tests, scans, builds and deploys a containerized Flask app to EC2, with all infrastructure defined in Terraform.

## Architecture
git push -> GitHub Actions (lint, test, Trivy scan) -> OIDC -> Amazon ECR -> SSM Run Command -> EC2 (Docker) -> CloudWatch + SNS alerts

## Tech stack
AWS (EC2, ECR, VPC, IAM, SSM, CloudWatch, SNS), Terraform, Docker, GitHub Actions, Trivy, Python/Flask

## Key design choices
- No stored AWS keys: GitHub authenticates through OIDC, and the role is limited to this repo's main branch.
- No SSH: port 22 is closed and the server is managed through SSM Session Manager.
- Least-privilege IAM: the pipeline can only push to one ECR repo and send commands to one instance.
- Images are tagged with the commit SHA, so any version can be redeployed.
- CloudWatch alarms for CPU and status checks send email alerts through SNS.

## Run it
terraform init, then terraform apply -var="alert_email=vkanowjia1708@gmail.com"

## Screenshots
(pipeline run, ECR repo, EC2 instance, live site, CloudWatch alarms)