aws_region    = "ap-south-1"
project_name  = "devops-infra"
environment   = "staging"

vpc_cidr             = "10.0.0.0/16"
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.20.0/24"]
availability_zones   = ["ap-south-1a", "ap-south-1b"]

ec2_instance_type = "t3.micro"
key_name          = "devops-key"

container_image   = "nginx:alpine"
container_port    = 80
ecs_desired_count = 2
