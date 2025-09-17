# AWS → Splunk Lookup Pipeline

This project sets up an automated pipeline to manage lookup tables from GitHub → AWS S3 → Splunk.

## 📂 Project Structure

- **infra/main.tf** → Terraform config (S3, IAM, Lambda, triggers)
- **lambda_deploy/lambda_deploy_splunk.py** → Python Lambda for uploading lookups to Splunk
- **.github/workflows/push_lookups.yml** → GitHub Action to sync lookup tables into S3
- **lookups/sample.csv** → Example lookup table

---

## 🚀 Step-by-Step Setup

### 1. Deploy Infrastructure with Terraform
1. Install [Terraform](https://developer.hashicorp.com/terraform/downloads).
2. Navigate to the `infra/` folder:
   ```bash
   cd infra
   terraform init
   terraform apply -auto-approve
   ```
3. Terraform will create:
   - S3 bucket (`nsg-lookup-tables` by default)
   - IAM role & policies
   - Lambda function that pushes lookups into Splunk

You can override defaults with variables (e.g. `-var="bucket_name=my-bucket"`).

---

### 2. Configure GitHub Actions
1. In your GitHub repo, go to **Settings → Secrets and variables → Actions → New repository secret**.
2. Add these secrets:
   - `AWS_REGION` → e.g. `us-east-1`
   - `AWS_ACCESS_KEY_ID` → from IAM user or role
   - `AWS_SECRET_ACCESS_KEY` → from IAM user or role
   - `LOOKUP_BUCKET` → S3 bucket name (from Terraform output)

Now whenever you push files under `lookups/`, they will sync to S3 automatically.

---

### 3. Configure Splunk Access
The Lambda requires a Splunk token.

**Option A – Use AWS Secrets Manager (recommended):**
1. Create a secret in Secrets Manager:
   ```json
   { "token": "yoursplunktokenhere" }
   ```
2. Pass its ARN to Terraform:
   ```bash
   terraform apply -var="splunk_secret_arn=arn:aws:secretsmanager:..."
   ```

**Option B – Use Environment Variable (not recommended for production):**
Modify `infra/main.tf` to set `SPLUNK_TOKEN` directly.

Also update `SPLUNK_URL` to point to your Splunk instance.

---

### 4. Test the Pipeline
1. Commit a CSV file into `lookups/` folder.
2. Push to GitHub:
   ```bash
   git add lookups/mylookup.csv
   git commit -m "Add lookup"
   git push
   ```
3. GitHub Action uploads file → S3 → S3 triggers Lambda → Lambda pushes lookup into Splunk.

---

## ✅ Done!
Your GitHub lookups are now automatically synced to Splunk via AWS.
