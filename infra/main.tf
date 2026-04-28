
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-infraetlspark-0bf9sgmw"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-infraetlspark-0bf9sgmw"
    encrypt        = true
  }
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

resource "random_string" "suffix" {
  length  = 14
  special = false
  upper   = false
}

locals {
  bucket_name = "data-pipeline-${random_string.suffix.result}"
  job_name    = "api-to-postgres-etl-${random_string.suffix.result}"
  script_key  = "scripts/glue_etl.py"
}

resource "aws_s3_bucket" "data_pipeline" {
  bucket        = local.bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "data_pipeline" {
  bucket = aws_s3_bucket.data_pipeline.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data_pipeline" {
  bucket = aws_s3_bucket.data_pipeline.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_object" "glue_test_script" {
  bucket       = aws_s3_bucket.data_pipeline.id
  key          = local.script_key
  content      = <<-EOT
print("Hello from TEST script")
EOT
  content_type = "text/x-python"
}

data "aws_iam_policy_document" "glue_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "glue_job_role" {
  name               = "api-to-postgres-etl-role-${random_string.suffix.result}"
  assume_role_policy  = data.aws_iam_policy_document.glue_assume_role.json
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"]
}

data "aws_iam_policy_document" "glue_s3_access" {
  statement {
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]
    resources = [
      aws_s3_bucket.data_pipeline.arn,
      "${aws_s3_bucket.data_pipeline.arn}/*"
    ]
  }
}

resource "aws_iam_role_policy" "glue_s3_access" {
  name   = "api-to-postgres-etl-s3-access-${random_string.suffix.result}"
  role   = aws_iam_role.glue_job_role.id
  policy = data.aws_iam_policy_document.glue_s3_access.json
}

resource "aws_glue_job" "api_to_postgres_etl" {
  name              = local.job_name
  role_arn          = aws_iam_role.glue_job_role.arn
  glue_version      = "5.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  max_retries       = 0
  timeout           = 2880
  execution_class   = "STANDARD"

  command {
    name            = "glueetl"
    script_location = "s3://${aws_s3_bucket.data_pipeline.bucket}/${aws_s3_object.glue_test_script.key}"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--enable-metrics"                   = ""
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-continuous-log-filter"     = "true"
    "--TempDir"                          = "s3://${aws_s3_bucket.data_pipeline.bucket}/temp/"
    "--job-bookmark-option"              = "job-bookmark-disable"
    "--output_path"                      = "s3://${aws_s3_bucket.data_pipeline.bucket}/output/"
  }

  execution_property {
    max_concurrent_runs = 1
  }

  depends_on = [
    aws_s3_bucket.data_pipeline,
    aws_s3_object.glue_test_script
  ]
}
