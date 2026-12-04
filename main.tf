resource "aws_vpc" "syed_zaka" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true

  tags = {
    Name = "syed zaka"
  }
}

resource "aws_subnet" "szaka-public" {
  vpc_id     = aws_vpc.syed_zaka.id
  cidr_block = "10.0.1.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "szaka-public"
  }
}

resource "aws_subnet" "szaka-private" {
  vpc_id     = aws_vpc.syed_zaka.id
  cidr_block = "10.0.2.0/24"

  tags = {
    Name = "szaka-private"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.syed_zaka.id

  tags = {
    Name = "szaka-igw"
  }
}

resource "aws_eip" "szaka_gateway_eip" {
  domain = "vpc"

  tags = {
    Name = "szaka-eip"
  }
}

resource "aws_nat_gateway" "NatGW" {
  allocation_id = aws_eip.szaka_gateway_eip.id
  subnet_id     = aws_subnet.szaka-public.id

  tags = {
    Name = "gw NAT"
  }
  depends_on = [aws_internet_gateway.igw]
}

resource "aws_route_table" "szaka-public_rt" {
  vpc_id = aws_vpc.syed_zaka.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = {
    Name = "szaka_public_rt"
  }
}	

resource "aws_route_table_association" "szaka_Pblc_Asct" {
  subnet_id      = aws_subnet.szaka-public.id
  route_table_id = aws_route_table.szaka-public_rt.id
}

resource "aws_route_table" "szaka-prvt_rt" {
  vpc_id = aws_vpc.syed_zaka.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_nat_gateway.NatGW.id
  }
  tags = {
    Name = "szaka_prvt_rt"
  }
}	

resource "aws_route_table_association" "szaka_prvt_Asct" {
  subnet_id      = aws_subnet.szaka-private.id
  route_table_id = aws_route_table.szaka-prvt_rt.id
}

resource "aws_security_group" "allow_ssh_Bastion" {
  name        = "allow_ssh_Bastion"
  vpc_id      = aws_vpc.syed_zaka.id

  tags = {
    Name = "szaka-bastion-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_ssh_Bastion_Rule" {
  security_group_id = aws_security_group.allow_ssh_Bastion.id
  cidr_ipv4         = "187.79.133.158/32"
  from_port         = 22
  ip_protocol       = "tcp"
  to_port           = 22
}

resource "aws_security_group" "allow_ssh_web" {
  name        = "allow_ssh_web"
  vpc_id      = aws_vpc.syed_zaka.id

  tags = {
    Name = "szaka-web-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_ssh_web_rule" {
  security_group_id = aws_security_group.allow_ssh_web.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
  referenced_security_group_id = "sg-0c2c701a64fa0637b"
}

resource "aws_vpc_security_group_ingress_rule" "allow_HTTP_web_rule" {
  security_group_id = aws_security_group.allow_ssh_web.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = "sg-0c2c701a64fa0637b"
}

# 1. Generate a secure RSA private key locally
resource "tls_private_key" "ec2_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# 2. Upload the public key to AWS to create the Key Pair
resource "aws_key_pair" "generated_key" {
  key_name   = "my-terraform-key"
  public_key = tls_private_key.ec2_key.public_key_openssh
}

# 3. Save the private key (.pem) to your local machine so you can SSH later
resource "local_file" "private_key_pem" {
  content         = tls_private_key.ec2_key.private_key_pem
  filename        = "${path.module}/my-terraform-key.pem"
  file_permission = "0400" # Sets read-only permissions for SSH
}

resource "aws_instance" "bastion_ec2" {
  ami           = "resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  instance_type = "t3.micro"
  subnet_id = aws_subnet.szaka-public.id
  key_name      = aws_key_pair.generated_key.key_name

  tags = {
    Name = "szaka_bastion"
  }
  vpc_security_group_ids = [aws_security_group.allow_ssh_Bastion.id]
}

resource "aws_instance" "web_ec2" {
  ami           = "resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  instance_type = "t3.micro"
  subnet_id = aws_subnet.szaka-private.id
  associate_public_ip_address = false
  key_name = aws_key_pair.generated_key.key_name

  user_data = <<-EOF
    #!/bin/bash
    dnf install -y httpd
    TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
    IID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
    echo "<h1>Syed Zaka Ur Rahman</h1><p>Instance: $IID</p>" > /var/www/html/index.html
    systemctl enable --now httpd
  EOF

  tags = {
    Name = "szaka_web"
  }
  vpc_security_group_ids = [aws_security_group.allow_ssh_web.id]
}