variable "aws_region" {
  description = "AWS Region (Mumbai)"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Project prefix for AWS resources"
  type        = string
  default     = "conceptpulse"
}

variable "instance_type" {
  description = "Free-Tier eligible EC2 instance type (t2.micro or t3.micro)"
  type        = string
  default     = "t2.micro"
}

variable "key_name" {
  description = "Existing EC2 Key Pair name in ap-south-1 for SSH access"
  type        = string
}

variable "frontend_repo_url" {
  description = "Public GitHub URL for conceptpulse-frontend"
  type        = string
  default     = "https://github.com/Ayusha27/conceptpulse-frontend.git"
}

variable "backend_repo_url" {
  description = "Public GitHub URL for conceptpulse-backend"
  type        = string
  default     = "https://github.com/Ayusha27/conceptpulse-backend.git"
}

variable "infra_repo_url" {
  description = "Public GitHub URL for conceptpulse-infra"
  type        = string
  default     = "https://github.com/Ayusha27/conceptpulse-infra.git"
}