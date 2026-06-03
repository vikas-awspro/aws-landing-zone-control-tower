variable "aws_region" {
  type    = string
  default = "ap-south-1"
}

variable "github_org" {
  type        = string
  description = "GitHub organisation that owns the landing-zone repo (used in OIDC trust policy)."
  default     = "vikas-awspro"
}

variable "github_repo" {
  type        = string
  description = "GitHub repository name (used in OIDC trust policy)."
  default     = "aws-landing-zone-control-tower"
}

variable "role_name_prefix" {
  type    = string
  default = "GitHubActions"
}
