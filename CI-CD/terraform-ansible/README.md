# Shipping application with Terraform and Ansible

This local lab separates infrastructure provisioning from Linux configuration. Terraform manages a Docker network, an Ubuntu container, and a shipping application container. Ansible installs and configures Nginx in the Ubuntu container as the web entry point for the application.

Ubuntu on WSL runs the tools. Docker Desktop provides the container engine. The target is a Linux container, not a virtual machine, and does not run systemd. Ansible connects through Docker's command-line interface rather than SSH.

Request flow: **browser on port 8086 → Nginx → shipping application on port 8080 inside the Docker network**.

## Initialise Terraform

Run these commands in the Ubuntu-24.04 terminal:

```bash
cd "/mnt/c/Users/yaswa/Desktop/My Devops Projects/CI-CD/terraform-ansible/terraform"
terraform init
terraform validate
terraform plan
```

`init` downloads the Docker provider and writes a dependency lock file. `validate` checks the configuration. `plan` previews the infrastructure changes without applying them.

### WSL provider-download workaround

If Terraform cannot resolve or reach the registry while `curl -4` works, run:

```bash
bash init-ipv4.sh
```

The helper downloads the pinned Linux x86_64 provider and its published checksums from the provider's GitHub release using HTTPS over IPv4. It checks the archive's SHA-256 checksum, then runs `terraform init -plugin-dir` against a local provider mirror. Terraform does not need to query the registry for this initialisation. The downloaded files remain under the ignored `.terraform/` directory.

The checksum is obtained from the same release; this check detects corruption but is not an independent verification of the publisher's signing key. Terraform can report the locally installed provider as unauthenticated. Keep the resulting lock file for subsequent integrity checks.

The initial configuration declares an Ubuntu image, a separate Docker network, and a container named `shipping-ansible-host`. Port 8086 is reserved for the web entry point; it will not serve a page until Ansible configures the web server.

Terraform state stays local and is excluded from Git. Commit `.terraform.lock.hcl` to preserve the provider selection. Do not use an ephemeral CI runner to apply this local infrastructure without preserving and coordinating its state.

## Current status

The manual deployment was verified on 13 December 2026:

- Terraform created the network and containers.
- Ansible configured Nginx and passed the application health and shipping-calculation checks.
- A repeat Ansible run returned `changed=0` and `failed=0`.
- The website worked through Nginx at port 8086.

The [CI/CD workflow](../../.github/workflows/terraform-ansible.yml) completed successfully on 14 December 2026. Both the build/publish job and the local Terraform/Ansible deployment job passed. The running container's source revision matched the first pipeline commit, `16cee8489046245d927f7d5b75002cfb61b64950`. The later shared badge update also passed both jobs in [run 49271413751](https://github.com/Aasritha-Musunuri/Devops/actions/runs/49271413751).

Read the [walkthrough](WALKTHROUGH.md) for the tool roles, pipeline steps, and state handling. [Deployment evidence](docs/EVIDENCE.md) records the verified runs and screenshot filenames.

## Configure the web entry point

From the `terraform` directory, review and apply the additional application image and container:

```bash
terraform plan
terraform apply
```

Then run the playbook from the project directory:

```bash
cd ..
ansible-playbook -i ansible/inventory.yml ansible/configure.yml --syntax-check
ansible-playbook -i ansible/inventory.yml ansible/configure.yml
```

Ansible connects to `shipping-ansible-host` through Docker, bootstraps Python if needed, installs Nginx, and writes its routing configuration. Nginx forwards requests to `shipping-ansible-app:8080` over the project network. The playbook checks the health endpoint and a shipping calculation through Nginx.

The Ubuntu target is a container without systemd, so the playbook starts Nginx directly. This is a configuration-management lab rather than a full Linux VM setup. The browser entry point is http://localhost:8086 once configuration succeeds. The application container has no published host port.

## Nginx startup check

The first playbook run encountered an empty `/run/nginx.pid` file. Checking only whether that file existed caused the start task to skip Nginx, and the reload failed. The corrected task checks for a live Nginx process before deciding whether to start it.

## Files kept local

Terraform state, its backups, provider downloads, and saved plan files are excluded from Git. The dependency lock file is committed to record the provider version and local installation checksum. The existing Java, Azure Pipelines, and Kubernetes project files are separate from this lab.

## CI/CD setup

The build job runs on a standard GitHub-hosted Ubuntu runner. It tests and publishes the .NET application, builds the runtime image, and uploads it to the existing public `shipping-k8s` package. Tags use `ta-<source-commit>` to keep this pipeline's images distinct from the Kubernetes project's images.

The deployment job runs on the local Ubuntu runner with labels `self-hosted`, `Linux`, `X64`, and `terraform-ansible`. It runs only for `main`, outside pull requests. Pull-request validation runs on GitHub-hosted runners.

### Preserve the existing Terraform state

Run this once from the original project in Ubuntu, before starting the pipeline:

```bash
cd "/mnt/c/Users/yaswa/Desktop/My Devops Projects/CI-CD/terraform-ansible"
bash scripts/prepare-state.sh
```

The helper copies the existing infrastructure state, an initial backup, and the downloaded provider mirror into `~/devops-state/terraform-ansible`. It will not overwrite an existing persistent state file. These files stay outside the runner's checkout and outside Git.

After this preparation, the persistent state is authoritative. Do not continue applying from the old state in the original `terraform` directory. Use the deployment script, which initialises the local backend with the persistent state path. Retain the original state as a migration backup.

### Deployment steps

`scripts/deploy.sh` takes the published image name as its argument. It validates the image tag, locks the local deployment directory, initialises Terraform from the local provider mirror, validates the configuration, saves a plan, and applies that exact plan. It refuses to proceed if the prepared state or mirror is missing.

After Terraform replaces the application container, the script runs Ansible with `force_nginx_reload=true`. Nginx must reload even when its configuration text is unchanged, because the replacement application container can have a new network address. Health, shipping-calculation, and webpage checks run through Nginx. The script also compares the running container's image ID with the requested image's ID.

The saved plan is removed on exit; state and its local backup remain in the persistent directory. Local file locking and workflow concurrency prevent overlapping deployments using this setup. The pipeline has no automatic rollback; deployment errors fail the job and need investigation.
