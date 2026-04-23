variable "region" {
  description = "AWS Region"
  type        = string
  default     = "us-east-1"
}

variable "availability_zone_1" {
  description = "First AZ for ALB"
  type        = string
  default     = "us-east-1a"
}

variable "availability_zone_2" {
  description = "Second AZ for ALB"
  type        = string
  default     = "us-east-1b"
}

variable "instance_type" {
  description = "EC2 Instance Type (CPU r5.2xlarge for fallback)"
  type        = string
  default     = "r5.2xlarge"
}

variable "root_volume_size" {
  description = "Root volume size in GB"
  type        = number
  default     = 100
}
