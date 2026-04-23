output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.ai_alb.dns_name
}

output "bastion_public_ip" {
  description = "Public IP of Bastion Host"
  value       = aws_instance.bastion.public_ip
}

output "cpu_node_private_ip" {
  description = "Private IP of CPU Node"
  value       = aws_instance.cpu_node.private_ip
}

output "endpoint_url" {
  description = "Endpoint URL for LightGBM benchmark API"
  value       = "http://${aws_lb.ai_alb.dns_name}/benchmark"
}

output "benchmark_completion_time" {
  description = "Time to benchmark completion (record manually)"
  value       = "Please SSH into CPU node and check benchmark_results.json"
}
