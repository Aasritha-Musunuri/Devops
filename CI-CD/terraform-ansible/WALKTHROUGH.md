# Shipping deployment with Terraform and Ansible

This project uses the existing .NET shipping calculator to practise infrastructure provisioning, Linux configuration, and automated deployment. GitHub Actions builds the application; Terraform manages its local infrastructure; Ansible configures Nginx and checks the deployed application.

## Deployment flow

1. Application or project changes are pushed to `main`.
2. A GitHub-hosted Ubuntu runner checks out the source and installs the .NET 10 SDK.
3. `dotnet test` restores dependencies, builds the solution, and runs its tests.
4. `dotnet publish --no-build` collects the tested application files.
5. Docker builds a runtime image from those files and publishes it to GitHub Container Registry.
6. A self-hosted runner in Ubuntu on WSL receives the deployment job.
7. Terraform plans and applies the image update using the persistent local state.
8. Ansible configures Nginx, reloads it, and checks health, the website, and a shipping calculation.
9. The deployment script compares the running container's image ID with the published image's ID.

The first five steps provide CI and image publication. The remaining steps provide CD. Argo CD and Kubernetes belong to the previous project; this pipeline deploys directly to Docker using Terraform and Ansible.

## Infrastructure and request routing

Ubuntu-24.04 on WSL runs Terraform, Ansible, and the GitHub Actions runner. Docker Desktop supplies the Linux container engine through WSL integration.

Terraform declares a project network, an Ubuntu image, a published application image, and two containers:

- `shipping-ansible-host`: Ubuntu with Nginx installed and configured by Ansible. Host port 8086 maps to its port 80.
- `shipping-ansible-app`: the .NET application listening on port 8080 inside the project network, with no published host port.

Browser requests follow this route:

**localhost:8086 → Nginx → shipping-ansible-app:8080**

Nginx is a reverse proxy: it receives the request and forwards it to the application. Docker DNS resolves the application container name within `shipping-ansible-network`.

The Ubuntu target is a container, not a full virtual machine, so the playbook starts Nginx directly instead of using systemd. This keeps the lab small while providing a Linux configuration target.

## Why both Terraform and Ansible?

Terraform describes which infrastructure should exist. Its state records which real Docker resources correspond to the declarations. Changing the application image causes Terraform to replace the application container when necessary.

Ansible describes how the Ubuntu environment should be configured. The playbook installs Python if needed, installs Nginx, writes the proxy configuration, starts Nginx if it is not running, and verifies the application.

Ansible connects through the Docker CLI using `community.docker.docker`. This local lab does not need an SSH server, SSH keys, or passwords in inventory.

The repeated manual playbook run returned `changed=0` and `failed=0`: the desired configuration was already present. This is idempotence. The automated deployment deliberately requests a Nginx reload after an application container replacement because its network address can change.

## Pipeline YAML explained

The executable workflow is [terraform-ansible.yml](../../.github/workflows/terraform-ansible.yml).

### Triggers and job selection

`push` runs for matching changes on `main`. `pull_request` builds matching proposed changes without deploying them. `workflow_dispatch` permits a manual run.

Path filters cover the reused .NET application, this project, and the workflow file. Shared application changes can therefore trigger the earlier projects' workflows as well.

The build job uses `ubuntu-latest`. The deployment job uses `[self-hosted, Linux, X64, terraform-ansible]`, selecting the Ubuntu runner named `terraform-ansible-wsl`. It runs only on this repository's `main` branch, outside pull requests.

`needs: build` prevents deployment when the build fails. Timeouts limit stuck jobs, and deployment concurrency prevents simultaneous workflow deployments to the same local target.

### Build, test, and publish

Checkout downloads the source without persisting Git credentials. Setup-dotnet provides the SDK. Failed tests stop the job before image publication.

The deployment Dockerfile packages published files into an ASP.NET runtime image. It does not compile a second copy of the source. The workflow also checks the Bash scripts' syntax.

The registry package is the existing public `shipping-k8s` package. This project uses `ta-<source-commit>` tags, keeping its images separate from the Kubernetes project's tags. The source revision is also stored in a Docker image label.

The build job uses GitHub's temporary `GITHUB_TOKEN` with `packages: write` to publish. No personal access token is saved in the project. The image is public so the local deployment can pull it without registry credentials.

### Terraform deployment

The deployment script validates the image argument and checks that the prepared state and provider mirror exist. It refuses to initialise an empty infrastructure state by accident.

It acquires a local file lock, initialises the local backend, validates the configuration, writes a saved plan, and applies that exact plan. Terraform also locks its state during operations. The plan file is removed when the script exits.

The new image can replace `shipping-ansible-app`. The network and configured Ubuntu host remain managed by the same state. This direct container replacement can cause a brief interruption; it is not a zero-downtime rolling deployment.

### Ansible configuration and verification

After applying Terraform, the script runs `configure.yml` with `force_nginx_reload=true`. Nginx reloads its proxy configuration and resolves the current application container address.

Checks run through Nginx inside the Ubuntu target:

- `/health` returns HTTP 200 and JSON status `ok`.
- `/api/shipping?amount=499` returns shipping 50 and total 549.
- `/` returns the page containing the shipping form.

Finally, Docker image IDs are compared to confirm that the application container uses the requested image. Failures stop the job. Automatic rollback has not been implemented.

## Persistent state and runner folders

The runner is installed at `~/devops-runners/terraform-ansible`. Its working checkout is temporary deployment input, not the location for infrastructure state.

`scripts/prepare-state.sh` copied the original state and an initial backup into `~/devops-state/terraform-ansible`. It also copied the provider mirror. The persistent state is authoritative after this preparation; the old state in the development folder is retained only as a migration backup.

Future deployment jobs initialise Terraform with that persistent state path. They do not depend on the runner retaining its previous checkout. State, backups, downloaded providers, and saved plans are excluded from Git and are not uploaded as workflow artifacts.

For manual deployment after state preparation, use the deployment script from the project directory:

```bash
bash scripts/deploy.sh ghcr.io/aasritha-musunuri/shipping-k8s:ta-SOURCE_COMMIT
```

Replace `SOURCE_COMMIT` with the full commit ID of an image already published by this workflow. Do not apply the old development-folder state independently.

## Issues encountered

### WSL and Docker access

Docker Desktop integration was enabled for Ubuntu-24.04. The Ubuntu user was added to the Docker group so the tools could access the socket without running the pipeline as root.

### Terraform provider download

Terraform encountered IPv6 routing and DNS failures, although `curl -4` could reach the download sites. `terraform/init-ipv4.sh` downloaded the pinned provider archive and its published checksum over IPv4, verified the SHA-256 checksum, and initialised Terraform from a local mirror. Temporary host-file entries used during diagnosis were removed.

The checksum came from the same published release; it was not an independent signing-key verification. The lock file records the installed Linux provider checksum. The deployment uses the preserved local mirror and read-only lock file rather than repeating the failing registry lookup.

### Nginx PID file

An empty PID file initially caused a file-existence check to skip starting Nginx. The reload then failed. The playbook now checks the PID and actual process before deciding whether to start Nginx.

### Shared application badge

The reused page originally displayed `.NET + Azure Pipelines`. It was changed to `.NET Shipping App` so the same application remains accurately labelled across the different deployment projects.

## Verified results

The [initial automated run](https://github.com/Aasritha-Musunuri/Devops/actions/runs/49252850703) passed both jobs. Docker inspection confirmed source revision `16cee8489046245d927f7d5b75002cfb61b64950` on the running container.

The [badge update run](https://github.com/Aasritha-Musunuri/Devops/actions/runs/49271413751) also passed both jobs. [Deployment evidence](docs/EVIDENCE.md) records the runs and screenshot locations.

## Resume a later session

Start Docker Desktop, open Ubuntu-24.04 as the same user, and start the runner when an automated deployment is needed:

```bash
cd ~/devops-runners/terraform-ansible
./run.sh
```

Keep that terminal open while it listens for jobs. The containers use the default restart policy `no`; if they stopped, Docker must start them before the application is available. A deployment through the script reconciles the Terraform resources and reruns Ansible, including Nginx startup checks.
