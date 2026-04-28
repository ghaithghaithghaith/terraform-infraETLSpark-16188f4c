output "random_suffix" {
  value = random_string.suffix.result
}

output "s3_bucket_name" {
  value = aws_s3_bucket.data_pipeline.id
}

output "s3_bucket_arn" {
  value = aws_s3_bucket.data_pipeline.arn
}

output "glue_script_object_arn" {
  value = aws_s3_object.glue_test_script.arn
}

output "glue_script_object_version_id" {
  value = aws_s3_object.glue_test_script.version_id
}

output "glue_job_name" {
  value = aws_glue_job.api_to_postgres_etl.id
}

output "glue_job_arn" {
  value = aws_glue_job.api_to_postgres_etl.arn
}

output "glue_job_role_arn" {
  value = aws_iam_role.glue_job_role.arn
}

output "glue_job_role_name" {
  value = aws_iam_role.glue_job_role.name
}

output "glue_script_s3_uri" {
  value = "s3://${aws_s3_bucket.data_pipeline.bucket}/${aws_s3_object.glue_test_script.key}"
}
