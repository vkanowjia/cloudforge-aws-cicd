# CloudForge: Interview Guide

Read this before any interview. Section 1 is the architecture, section 2 is how to explain it in 2 minutes, section 3 is the questions and answers.

## 1. Architecture

### 1.1 System overview

```mermaid
flowchart LR
  Dev["Developer"] -->|git push| GH["GitHub repo"]
  GH --> CI["GitHub Actions: build-and-test"]
  CI --> DEP["GitHub Actions: deploy"]
  DEP -->|OIDC token| IAM["AWS IAM role via STS"]
  DEP -->|docker push| ECR["Amazon ECR"]
  DEP -->|SSM Run Command| SSM["AWS Systems Manager"]
  SSM --> EC2["EC2 t3.micro with Docker and Elastic IP"]
  ECR -->|docker pull| EC2
  EC2 --> CW["CloudWatch alarms"]
  CW --> SNS["SNS email alerts"]
  User["User browser"] -->|HTTP port 80| EC2
```

### 1.2 What happens on every push

```mermaid
sequenceDiagram
  participant Dev
  participant GH as GitHub Actions
  participant AWS as AWS IAM and STS
  participant ECR
  participant SSM
  participant EC2
  Dev->>GH: git push to main
  GH->>GH: flake8, pytest, Docker build, Trivy scan
  GH->>AWS: send OIDC token
  AWS-->>GH: short-lived credentials
  GH->>ECR: push image tagged with commit SHA and latest
  GH->>SSM: send command to the instance
  SSM->>EC2: run pull and restart commands
  EC2->>ECR: pull the new image
  GH->>EC2: health check on /health
```

### 1.3 Infrastructure (all created with Terraform)

- VPC 10.0.0.0/16, one public subnet, internet gateway, route table
- Security group: only port 80 open. Port 22 (SSH) is closed.
- EC2 t3.micro, Amazon Linux 2023, encrypted gp3 disk, IMDSv2 required, Docker installed by user_data
- IAM role for EC2: SSM access plus ECR read-only
- ECR repository with scan on push and a lifecycle policy (keep last 5 images)
- GitHub OIDC provider and a deploy role limited to this repository and the main branch
- CloudWatch alarms (CPU above 80 percent, status check failed) sending email through SNS
- Elastic IP so the address never changes
- Terraform state in a private, versioned S3 bucket with native locking

## 2. The 2-minute explanation

"CloudForge is a CI/CD project I built on AWS. When I push code to the main branch, GitHub Actions checks the code style with flake8, runs tests with pytest, builds a Docker image and scans it with Trivy. If all of that passes, a deploy job logs in to AWS using OIDC, so there are no stored access keys. It pushes the image to Amazon ECR, tagged with the commit ID, then uses SSM Run Command to tell my EC2 server to pull the new image and restart the container. At the end it calls the /health endpoint and fails the pipeline if the app does not answer. All the infrastructure is written in Terraform, with state in S3. There is no SSH, I manage the server through SSM. CloudWatch alarms send me email through SNS if CPU is high or the server fails its checks."

## 3. Questions and answers

### Project basics

**Q1. What is this project?**
A fully automated pipeline: a git push builds, tests, scans and deploys a containerized Flask app to AWS EC2, and all the infrastructure is code.

**Q2. Why did you build it?**
To get real hands-on experience with the DevOps flow: source control, CI, CD, containers, Infrastructure as Code, security and monitoring, all on a real AWS account.

**Q3. What is the app?**
A small Flask app with a home page and a /health endpoint. The app is simple on purpose, the pipeline and the infrastructure are the focus.

**Q4. What tools did you use?**
AWS (EC2, ECR, VPC, IAM, SSM, CloudWatch, SNS, S3), Terraform, Docker, GitHub Actions, Trivy, Python and Flask.

### CI

**Q5. What does your CI do?**
It installs dependencies, lints with flake8, runs pytest, builds the Docker image and scans it with Trivy. If any step fails, nothing gets deployed.

**Q6. What is Trivy and what does your scan do?**
Trivy is a vulnerability scanner. My scan fails the pipeline if the image has a CRITICAL vulnerability that already has a fix available.

**Q7. Why lint and test before building?**
They are fast and cheap. Failing early saves time and stops bad code reaching the server.

**Q8. Tell me about a CI failure you fixed.**
My first run failed because the Trivy action version I used did not exist, so the job could not even start. I replaced it with the official Trivy Docker image. Then flake8 failed on a missing newline at the end of a file (W292), which I fixed.

### CD and deployment

**Q9. How does the deployment work?**
After CI passes on main, the deploy job gets temporary AWS credentials through OIDC, pushes the image to ECR, then uses SSM Run Command to make the EC2 pull the image, remove the old container and start the new one.

**Q10. Why SSM and not SSH?**
SSH needs an open port and key management. SSM uses IAM permissions, needs no open inbound port, and every command is logged. It is a smaller attack surface.

**Q11. How do you know the deploy worked?**
The last step calls /health with retries. If it never returns success, the pipeline fails.

**Q12. How would you roll back?**
Every image is tagged with its commit SHA in ECR. To roll back I redeploy an older SHA, either by reverting the commit and pushing, or by running the SSM command with the old tag.

**Q13. Is there downtime during deploy?**
A few seconds, because I stop the old container and start the new one on a single server. To avoid it I would use a load balancer with two instances, or ECS with rolling updates, or blue-green deployment.

**Q14. Why tag images with the commit SHA?**
It links every running version to an exact commit, so I can trace and redeploy any version. The latest tag is only a convenience.

### Security

**Q15. What is OIDC and why use it?**
OIDC lets GitHub prove its identity to AWS with a short-lived signed token. AWS checks the token against a trust policy and gives temporary credentials. There are no long-lived access keys stored in GitHub, so nothing can leak.

**Q16. How did you restrict who can assume the role?**
The role's trust policy checks the audience (sts.amazonaws.com) and the subject claim. The subject is locked to my repository and the main branch, so no other repo or branch can use it.

**Q17. Tell me about the OIDC problem you debugged.**
The deploy job failed with "Not authorized to perform sts:AssumeRoleWithWebIdentity". I added a debug step that decoded the real token. The subject claim now included numeric owner and repository IDs, so my trust policy never matched. I updated the policy to the exact subject and it worked. This taught me to look at the real data instead of guessing.

**Q18. What is least privilege in your project?**
The pipeline role can only push to one ECR repository and send commands to one instance. The EC2 role has SSM access and ECR read-only. Nothing uses admin rights except me in the console for learning.

**Q19. What else did you do for security?**
Port 22 is closed, the disk is encrypted, IMDSv2 is required, ECR scans images on push, the S3 state bucket blocks public access, and no secrets are stored in the repo.

**Q20. Why is the Terraform state file not in Git?**
State can contain sensitive values. It is stored in a private S3 bucket with versioning instead.

### Terraform

**Q21. Why Infrastructure as Code?**
It is repeatable, reviewable and version controlled. I can destroy and recreate the whole environment with a command.

**Q22. Why remote state in S3?**
So the state is not tied to my laptop, it is versioned for recovery, and it supports locking so two applies cannot run at once.

**Q23. What do plan and apply do?**
Plan shows what would change without changing anything. Apply makes the changes. I always read the plan first.

**Q24. What happens if someone changes a resource manually?**
Terraform sees the difference on the next plan (drift) and tries to bring it back to the code.

### Monitoring and operations

**Q25. How do you monitor it?**
CloudWatch alarms watch CPU (above 80 percent for 10 minutes) and EC2 status checks. They send email through an SNS topic.

**Q26. What did you learn about the public IP?**
The IP changed after the instance restarted and broke the pipeline because it was hardcoded. I fixed it with an Elastic IP.

**Q27. How do you control cost?**
A $5 monthly budget alert, a t3.micro, no NAT gateway, no load balancer, a small ECR lifecycle policy, and terraform destroy when I do not need it.

### Improvements and honesty

**Q28. What are the weaknesses of this project?**
One server (no high availability), a short downtime on deploy, only HTTP (no HTTPS), the instance ID is stored in the workflow file, and monitoring is basic (no logs or memory metrics).

**Q29. What would you improve next?**
HTTPS with a load balancer and ACM, Auto Scaling, ECS Fargate or Kubernetes, blue-green deployments, Prometheus and Grafana, centralized logs, and reading the instance by tag instead of hardcoding it.

**Q30. What was the hardest part?**
Debugging OIDC, because the error message does not say why it was rejected. Decoding the token and comparing it with the trust policy solved it.

## 4. Commands to know

- terraform init, plan, apply, destroy, output
- docker build, run, ps, logs, push, pull
- aws sts get-caller-identity, aws ecr get-login-password, aws ssm send-command
- git add, commit, push, log, status

## 5. Demo script (3 minutes)

1. Show the GitHub repo and README diagram.
2. Show the AWS console: EC2 instance, ECR image, CloudWatch alarms.
3. Open the live site.
4. Change the version text in app/app.py, commit and push.
5. Open the Actions tab and walk through the jobs while they run.
6. Refresh the site and show the new version.
7. Mention how you would roll back and what you would improve.

If the network fails, play the backup video.
