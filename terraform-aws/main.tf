# ===== VPC and Network Setup =====

resource "aws_vpc" "ai_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "ai-vpc"
  }
}

# ===== Public Subnet (for Bastion) =====

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.ai_vpc.id
  cidr_block              = "10.0.0.0/24"
  availability_zone       = var.availability_zone_1
  map_public_ip_on_launch = true

  tags = {
    Name = "ai-public-subnet"
  }
}

# ===== Private Subnet (for CPU Node) =====

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.ai_vpc.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = var.availability_zone_1

  tags = {
    Name = "ai-private-subnet"
  }
}

# ===== Private Subnet 2 (for ALB) =====

resource "aws_subnet" "private_2" {
  vpc_id            = aws_vpc.ai_vpc.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = var.availability_zone_2

  tags = {
    Name = "ai-private-subnet-2"
  }
}

# ===== Internet Gateway =====

resource "aws_internet_gateway" "ai_igw" {
  vpc_id = aws_vpc.ai_vpc.id

  tags = {
    Name = "ai-igw"
  }
}

# ===== Elastic IP for NAT Gateway =====

resource "aws_eip" "nat_eip" {
  domain = "vpc"

  tags = {
    Name = "ai-nat-eip"
  }

  depends_on = [aws_internet_gateway.ai_igw]
}

# ===== NAT Gateway (in Public Subnet for Private Subnet internet access) =====

resource "aws_nat_gateway" "ai_nat" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public.id

  tags = {
    Name = "ai-nat-gateway"
  }

  depends_on = [aws_internet_gateway.ai_igw]
}

# ===== Route Tables =====

# Public Route Table
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.ai_vpc.id

  route {
    cidr_block      = "0.0.0.0/0"
    gateway_id      = aws_internet_gateway.ai_igw.id
  }

  tags = {
    Name = "ai-public-rt"
  }
}

resource "aws_route_table_association" "public_rta" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public_rt.id
}

# Private Route Table (routes through NAT)
resource "aws_route_table" "private_rt" {
  vpc_id = aws_vpc.ai_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.ai_nat.id
  }

  tags = {
    Name = "ai-private-rt"
  }
}

resource "aws_route_table_association" "private_rta" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private_rt.id
}

resource "aws_route_table_association" "private_2_rta" {
  subnet_id      = aws_subnet.private_2.id
  route_table_id = aws_route_table.private_rt.id
}

# ===== Security Groups =====

# Bastion Security Group
resource "aws_security_group" "bastion_sg" {
  name        = "ai-bastion-sg"
  description = "Security group for Bastion host"
  vpc_id      = aws_vpc.ai_vpc.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]  # In production, restrict this!
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ai-bastion-sg"
  }
}

# CPU Node Security Group
resource "aws_security_group" "cpu_node_sg" {
  name        = "ai-cpu-node-sg"
  description = "Security group for CPU node"
  vpc_id      = aws_vpc.ai_vpc.id

  # SSH from Bastion
  ingress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion_sg.id]
  }

  # API port from ALB
  ingress {
    from_port       = 8000
    to_port         = 8000
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ai-cpu-node-sg"
  }
}

# ALB Security Group
resource "aws_security_group" "alb_sg" {
  name        = "ai-alb-sg"
  description = "Security group for ALB"
  vpc_id      = aws_vpc.ai_vpc.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ai-alb-sg"
  }
}

# ===== IAM Role for CPU Node =====

resource "aws_iam_role" "cpu_node_role" {
  name = "ai-cpu-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "cpu_node_logs" {
  role       = aws_iam_role.cpu_node_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "cpu_node_profile" {
  name = "ai-cpu-node-profile"
  role = aws_iam_role.cpu_node_role.name
}

# ===== EC2 Key Pair =====

resource "aws_key_pair" "ai_key" {
  key_name   = "ai-lab-key"
  public_key = file("${path.module}/ai-lab-key.pub")

  tags = {
    Name = "ai-lab-key"
  }
}

# ===== Bastion Host (t3.micro in Public Subnet) =====

data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "bastion" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = "t3.micro"
  key_name               = aws_key_pair.ai_key.key_name
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.bastion_sg.id]

  tags = {
    Name = "ai-bastion-host"
  }
}

# ===== CPU Node (r5.2xlarge in Private Subnet) =====

resource "aws_instance" "cpu_node" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = var.instance_type
  key_name                    = aws_key_pair.ai_key.key_name
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.cpu_node_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.cpu_node_profile.name
  associate_public_ip_address = false

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    delete_on_termination = true
  }

  user_data = base64encode(file("${path.module}/user_data.sh"))

  tags = {
    Name = "ai-cpu-node"
  }

  depends_on = [aws_nat_gateway.ai_nat]
}

# ===== Application Load Balancer =====

resource "aws_lb" "ai_alb" {
  name               = "ai-inference-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [aws_subnet.public.id, aws_subnet.private_2.id]

  tags = {
    Name = "ai-inference-alb"
  }
}

# ===== ALB Target Group =====

resource "aws_lb_target_group" "cpu_node_tg" {
  name        = "ai-cpu-node-tg"
  port        = 8000
  protocol    = "HTTP"
  vpc_id      = aws_vpc.ai_vpc.id
  target_type = "instance"

  health_check {
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    interval            = 30
    path                = "/health"
    matcher             = "200"
  }

  tags = {
    Name = "ai-cpu-node-tg"
  }
}

# ===== Register CPU Node with ALB =====

resource "aws_lb_target_group_attachment" "cpu_node_attachment" {
  target_group_arn = aws_lb_target_group.cpu_node_tg.arn
  target_id        = aws_instance.cpu_node.id
  port             = 8000
}

# ===== ALB Listener =====

resource "aws_lb_listener" "ai_alb_listener" {
  load_balancer_arn = aws_lb.ai_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.cpu_node_tg.arn
  }
}
