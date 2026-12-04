terraform {
  backend "s3" {
    bucket       = "cloudforge-tfstate-287347869509"
    key          = "cloudforge/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
  }
}
