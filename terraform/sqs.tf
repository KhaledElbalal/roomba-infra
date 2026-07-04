resource "aws_sqs_queue" "run_dlq" {
  name                      = "roomba-run-dlq-${var.env}"
  message_retention_seconds = 14 * 24 * 3600
}

resource "aws_sqs_queue" "runs" {
  name                       = "roomba-runs-${var.env}"
  visibility_timeout_seconds = 90
  receive_wait_time_seconds  = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.run_dlq.arn
    maxReceiveCount     = 3
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "run_dlq" {
  queue_url = aws_sqs_queue.run_dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.runs.arn]
  })
}
