terraform {
  required_version = ">= 1.2.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "bucket_name" {
  type    = string
  default = "nsg-lookup-tables"
}

variable "splunk_secret_arn" {
  type    = string
  default = ""
}

resource "aws_s3_bucket" "lookups" {
  bucket        = var.bucket_name
  force_destroy = true
}

resource "aws_iam_role" "lambda_role" {
  name = "nsg-deploy-lambda-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Effect = "Allow",
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "lambda_policy" {
  role = aws_iam_role.lambda_role.id
  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect   = "Allow",
        Action   = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:PutObject"
        ],
        Resource = [
          aws_s3_bucket.lookups.arn,
          "${aws_s3_bucket.lookups.arn}/*"
        ]
      },
      {
        Effect = "Allow",
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ],
        Resource = "*"
      },
      {
        Effect = "Allow",
        Action = [
          "secretsmanager:GetSecretValue"
        ],
        Resource = var.splunk_secret_arn != "" ? [var.splunk_secret_arn] : ["*"]
      }
    ]
  })
}

data "archive_file" "deploy_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../lambda_deploy"
  output_path = "${path.module}/../lambda_deploy_splunk.zip"
}

resource "aws_lambda_function" "deploy_splunk" {
  function_name = "nsg-deploy-splunk"
  runtime       = "python3.11"
  handler       = "lambda_deploy_splunk.lambda_handler"
  role          = aws_iam_role.lambda_role.arn
  filename      = data.archive_file.deploy_zip.output_path
  source_code_hash = filebase64sha256(data.archive_file.deploy_zip.output_path)
  timeout       = 120

  environment {
    variables = {
      BUCKET_NAME       = aws_s3_bucket.lookups.bucket
      SPLUNK_SECRET_ARN = var.splunk_secret_arn
    }
  }
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.deploy_splunk.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.lookups.arn
}

resource "aws_s3_bucket_notification" "notify_lambda" {
  bucket = aws_s3_bucket.lookups.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.deploy_splunk.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "lookups/"
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

output "s3_bucket_name" {
  value = aws_s3_bucket.lookups.bucket
}

output "lambda_name" {
  value = aws_lambda_function.deploy_splunk.function_name
}
