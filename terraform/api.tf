# ==========================================================
# 1. EXISTING S3 BUCKET
# ==========================================================

data "aws_s3_bucket" "gift_bucket" {
  bucket = "dancer-gift-bucket"
}


# ==========================================================
# 2. EXISTING IAM ROLE
# ==========================================================

data "aws_iam_role" "lambda_role" {
  name = "dancer-get-gifts-role-7dic53ti"
}


# ==========================================================
# 3. PACKAGE LAMBDA FUNCTION
# ==========================================================

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/lambda_function.py"
  output_path = "${path.module}/lambda_function.zip"
}


# ==========================================================
# 4. LAMBDA FUNCTION
# ==========================================================

resource "aws_lambda_function" "gift_lambda" {
  function_name = "dancer-get-gifts"

  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  role          = data.aws_iam_role.lambda_role.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.15"
  architectures = ["x86_64"]
}


# ==========================================================
# 5. API GATEWAY REST API
# ==========================================================

resource "aws_api_gateway_rest_api" "gift_api" {
  name        = "dancer-gift-api"
  description = "API for retrieving Dancer wishlist gifts"
}


# ==========================================================
# 6. /gifts RESOURCE
# ==========================================================

resource "aws_api_gateway_resource" "gifts" {
  rest_api_id = aws_api_gateway_rest_api.gift_api.id
  parent_id   = aws_api_gateway_rest_api.gift_api.root_resource_id
  path_part   = "gifts"
}


# ==========================================================
# 7. GET /gifts METHOD
# ==========================================================

resource "aws_api_gateway_method" "get_gifts" {
  rest_api_id   = aws_api_gateway_rest_api.gift_api.id
  resource_id   = aws_api_gateway_resource.gifts.id
  http_method   = "GET"
  authorization = "NONE"
}


# ==========================================================
# 8. CONNECT GET /gifts TO LAMBDA
# ==========================================================

resource "aws_api_gateway_integration" "get_gifts" {
  rest_api_id = aws_api_gateway_rest_api.gift_api.id
  resource_id = aws_api_gateway_resource.gifts.id
  http_method = aws_api_gateway_method.get_gifts.http_method

  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.gift_lambda.invoke_arn
}


# ==========================================================
# 9. /gifts/{id} RESOURCE
# ==========================================================

resource "aws_api_gateway_resource" "gift_id" {
  rest_api_id = aws_api_gateway_rest_api.gift_api.id
  parent_id   = aws_api_gateway_resource.gifts.id
  path_part   = "{id}"
}


# ==========================================================
# 10. GET /gifts/{id} METHOD
# ==========================================================

resource "aws_api_gateway_method" "get_gift_id" {
  rest_api_id   = aws_api_gateway_rest_api.gift_api.id
  resource_id   = aws_api_gateway_resource.gift_id.id
  http_method   = "GET"
  authorization = "NONE"

  request_parameters = {
    "method.request.path.id" = true
  }
}


# ==========================================================
# 11. CONNECT GET /gifts/{id} TO LAMBDA
# ==========================================================

resource "aws_api_gateway_integration" "get_gift_id" {
  rest_api_id = aws_api_gateway_rest_api.gift_api.id
  resource_id = aws_api_gateway_resource.gift_id.id
  http_method = aws_api_gateway_method.get_gift_id.http_method

  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.gift_lambda.invoke_arn
}


# ==========================================================
# 12. ALLOW API GATEWAY TO INVOKE LAMBDA
# ==========================================================

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowDancerTerraformAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.gift_lambda.function_name
  principal     = "apigateway.amazonaws.com"

  source_arn = "${aws_api_gateway_rest_api.gift_api.execution_arn}/*/GET/gifts*"
}


# ==========================================================
# 13. DEPLOY API GATEWAY
# ==========================================================

resource "aws_api_gateway_deployment" "gift_api" {
  rest_api_id = aws_api_gateway_rest_api.gift_api.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.gifts.id,
      aws_api_gateway_resource.gift_id.id,
      aws_api_gateway_method.get_gifts.id,
      aws_api_gateway_method.get_gift_id.id,
      aws_api_gateway_integration.get_gifts.id,
      aws_api_gateway_integration.get_gift_id.id
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }
}


# ==========================================================
# 14. API GATEWAY STAGE
# ==========================================================

resource "aws_api_gateway_stage" "gift_api" {
  deployment_id = aws_api_gateway_deployment.gift_api.id
  rest_api_id   = aws_api_gateway_rest_api.gift_api.id
  stage_name    = "prod"
}


# ==========================================================
# 15. OUTPUT API URL
# ==========================================================

output "gift_api_url" {
  description = "URL for retrieving gifts"

  value = "https://${aws_api_gateway_rest_api.gift_api.id}.execute-api.us-west-2.amazonaws.com/${aws_api_gateway_stage.gift_api.stage_name}/gifts"
}