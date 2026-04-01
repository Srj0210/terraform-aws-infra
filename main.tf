terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Uncomment for remote state (recommended for teams)
  # backend "s3" {
  #   bucket         = "my-terraform-state-bucket"
  #   key            = "infra/terraform.tfstate"
  #   region         = "ap-south-1"
  #   dynamodb_table = "terraform-locks"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Owner       = "suraj-maitra"
    }
  }
}

# ============================================================
#  VPC Module — isolated network with public/private subnets
# ============================================================
module "vpc" {
  source = "./modules/vpc"

  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  availability_zones   = var.availability_zones
}

# ============================================================
#  Security Groups — firewall rules
# ============================================================
module "security_groups" {
  source = "./modules/security-groups"

  project_name = var.project_name
  environment  = var.environment
  vpc_id       = module.vpc.vpc_id
}

# ============================================================
#  EC2 Instance — bastion / jump host
# ============================================================
module "ec2" {
  source = "./modules/ec2"

  project_name      = var.project_name
  environment       = var.environment
  instance_type     = var.ec2_instance_type
  subnet_id         = module.vpc.public_subnet_ids[0]
  security_group_id = module.security_groups.bastion_sg_id
  key_name          = var.key_name
}

# ============================================================
#  ECS Cluster — container orchestration
# ============================================================
module "ecs" {
  source = "./modules/ecs"

  project_name       = var.project_name
  environment        = var.environment
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  public_subnet_ids  = module.vpc.public_subnet_ids
  ecs_sg_id          = module.security_groups.ecs_sg_id
  alb_sg_id          = module.security_groups.alb_sg_id
  container_image    = var.container_image
  container_port     = var.container_port
  desired_count      = var.ecs_desired_count
}

# ============================================================
#  S3 + CloudFront — static asset hosting
# ============================================================
module "static_hosting" {
  source = "./modules/static-hosting"

  project_name = var.project_name
  environment  = var.environment
}
