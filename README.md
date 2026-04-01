# Terraform AWS Infrastructure

Production-ready AWS infrastructure written entirely as code. This project defines a complete cloud environment — VPC with public and private subnets, an ECS Fargate service behind a load balancer, a bastion host for SSH access, and S3 + CloudFront for static content delivery. Everything is modular, reusable, and follows AWS security best practices.

You don't need an AWS account to review this code. The architecture, module structure, and design decisions are the point.

![Terraform](https://img.shields.io/badge/Terraform-1.5+-7b42bc?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-Cloud-ff9900?logo=amazonwebservices&logoColor=white)
![IaC](https://img.shields.io/badge/Infrastructure-as%20Code-326ce5)

---

## What Gets Built

When you run `terraform apply`, this creates:

- **VPC** with 2 public and 2 private subnets across 2 availability zones
- **Internet Gateway** for public subnet internet access
- **NAT Gateway** so private subnets can pull packages without being exposed
- **Bastion Host** (EC2) in the public subnet for SSH jump access
- **ECS Fargate Cluster** running containers in private subnets
- **Application Load Balancer** routing traffic to ECS tasks
- **S3 Bucket** with versioning and encryption for static assets
- **CloudFront CDN** serving S3 content over HTTPS globally
- **Security Groups** enforcing least-privilege network access at every layer

---

## Architecture

```
                            Internet
                               |
                    ┌──────────┴──────────┐
                    |    CloudFront CDN    |
                    |    (HTTPS, cached)   |
                    └──────────┬──────────┘
                               |
                    ┌──────────┴──────────┐
                    |    S3 Bucket         |
                    |    (static assets)   |
                    └─────────────────────┘

                            Internet
                               |
                    ┌──────────┴──────────┐
                    |  Internet Gateway    |
                    └──────────┬──────────┘
                               |
         ┌─────────────────────┴─────────────────────┐
         |                   VPC (10.0.0.0/16)                        |
         |                                                            |
         |   Public Subnets                Private Subnets            |
         |   ┌──────────────┐              ┌──────────────┐          |
         |   | 10.0.1.0/24  |              | 10.0.10.0/24 |          |
         |   | AZ-a         |              | AZ-a         |          |
         |   |              |              |              |          |
         |   | [Bastion]    |   NAT GW     | [ECS Tasks]  |          |
         |   | [ALB]        |─────────────>| (Fargate)    |          |
         |   └──────────────┘              └──────────────┘          |
         |   ┌──────────────┐              ┌──────────────┐          |
         |   | 10.0.2.0/24  |              | 10.0.20.0/24 |          |
         |   | AZ-b         |              | AZ-b         |          |
         |   |              |              |              |          |
         |   | [ALB]        |              | [ECS Tasks]  |          |
         |   └──────────────┘              └──────────────┘          |
         └────────────────────────────────────────────────────────────┘

         Security Groups:
         - Bastion SG: SSH (22) from internet
         - ALB SG: HTTP (80) + HTTPS (443) from internet
         - ECS SG: All traffic from ALB SG only (zero public exposure)
```

---

## Module Structure

The infrastructure is split into five focused modules. Each module has its own variables, outputs, and a single responsibility.

```
terraform-aws-infra/
├── main.tf                         # Root — wires modules together
├── variables.tf                    # All input variables with validation
├── outputs.tf                      # Key outputs (IPs, DNS names, bucket)
├── terraform.tfvars                # Default values for staging
│
├── modules/
│   ├── vpc/                        # Network foundation
│   │   ├── main.tf                 # VPC, subnets, IGW, NAT, route tables
│   │   ├── variables.tf
│   │   └── outputs.tf
│   │
│   ├── security-groups/            # Firewall rules
│   │   └── main.tf                 # Bastion SG, ALB SG, ECS SG
│   │
│   ├── ec2/                        # Bastion host
│   │   └── main.tf                 # EC2 instance with user data
│   │
│   ├── ecs/                        # Container service
│   │   └── main.tf                 # Cluster, task def, service, ALB
│   │
│   └── static-hosting/             # CDN + storage
│       └── main.tf                 # S3, CloudFront, OAC, bucket policy
│
└── README.md
```

---

## Security Decisions

Every choice here was deliberate:

**ECS tasks run in private subnets.** They have no public IP. The only way to reach them is through the ALB. This is how you reduce attack surface — if someone compromises a container, they can't be reached directly from the internet.

**The bastion host is the only SSH entry point.** To access anything in the private subnet, you SSH into the bastion first. In production, you'd restrict the bastion SG to your office IP instead of 0.0.0.0/0.

**ECS security group only allows traffic from the ALB security group.** Not from a CIDR range — from a specific security group. This means even other resources in the same VPC can't reach the containers unless they're behind the ALB.

**S3 bucket blocks all public access.** Content is served exclusively through CloudFront using Origin Access Control. No one can access the bucket directly, even if they know the bucket name.

**IMDSv2 is enforced on the bastion host.** This prevents SSRF attacks from stealing instance credentials through the metadata service. It's a one-line setting that many people skip.

**All EBS volumes are encrypted.** Default encryption on the bastion host's root volume. Data at rest should always be encrypted — there's no good reason not to.

---

## Design Decisions

**Why Fargate instead of EC2-backed ECS?**
Fargate removes the need to manage, patch, and scale EC2 instances underneath your containers. You define CPU and memory per task, and AWS handles the rest. For most workloads, it's simpler and often cheaper when you account for the operational overhead of managing instances.

**Why a single NAT Gateway instead of one per AZ?**
Cost. A NAT Gateway costs roughly $32/month plus data processing charges. For staging or small production workloads, one is enough. For high-availability production, you'd add one per AZ — the module structure makes that a straightforward change.

**Why modular structure?**
Because infrastructure grows. Today it's one service. In six months, it might be five. With modules, adding a second ECS service means calling the module again with different variables — not copy-pasting hundreds of lines of Terraform.

**Why default tags on the provider?**
Every resource automatically gets Project, Environment, ManagedBy, and Owner tags. This matters when you're looking at an AWS bill trying to figure out which team owns what. It also makes cleanup easier — you can find and delete everything tagged with a specific project name.

---

## How to Use

```bash
# Initialize Terraform
terraform init

# Preview what will be created
terraform plan

# Apply the infrastructure
terraform apply

# Destroy everything when done
terraform destroy
```

To customize for your environment, edit `terraform.tfvars`:

```hcl
aws_region    = "ap-south-1"
environment   = "staging"       # dev, staging, or production
ec2_instance_type = "t3.micro"
ecs_desired_count = 2
```

---

## Outputs

After applying, Terraform prints:

| Output | Description |
|--------|-------------|
| `vpc_id` | The VPC identifier |
| `bastion_public_ip` | SSH into this to reach private resources |
| `alb_dns_name` | Point your domain here to reach the ECS service |
| `cloudfront_domain` | CDN URL for static content |
| `s3_bucket_name` | Upload static assets here |

---

## Technologies

- **Terraform 1.5+** — infrastructure as code
- **AWS VPC** — network isolation with public/private subnets
- **AWS ECS Fargate** — serverless container orchestration
- **AWS ALB** — application load balancing with health checks
- **AWS EC2** — bastion host with IMDSv2 enforcement
- **AWS S3** — encrypted, versioned object storage
- **AWS CloudFront** — global CDN with OAC authentication
- **AWS IAM** — least-privilege roles and policies

---

## Author

**Suraj Maitra** — Cloud & DevOps Engineer
- GitHub: [Srj0210](https://github.com/Srj0210)
- LinkedIn: [suraj-maitra](https://linkedin.com/in/suraj-maitra-066934161)
