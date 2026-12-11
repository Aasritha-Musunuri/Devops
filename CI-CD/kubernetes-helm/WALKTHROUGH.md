# Shipping application: from a Git push to Kubernetes

This project deploys the existing .NET shipping calculator through GitHub Actions, GitHub Container Registry, Helm, and Argo CD. The Kubernetes cluster runs locally in Minikube using Docker Desktop's Linux container engine.

The application calculates shipping charges: orders below Rs. 500 have a Rs. 50 charge, and orders of Rs. 500 or more have free shipping. Its `/health` endpoint reports whether the application is responding.

## The complete flow

1. A change to the application is pushed to `main` on GitHub.
2. GitHub Actions restores dependencies, builds the solution, and runs its automated tests.
3. The tested application is published into a folder of runtime files.
4. Docker packages those files into an image tagged with the source commit ID.
5. The image is uploaded to GitHub Container Registry.
6. A second pipeline job commits that image tag into the Helm values file in Git.
7. Argo CD detects the updated configuration and applies it to Minikube.
8. Kubernetes pulls the image, starts a new Pod, and checks its health before sending traffic to it.

GitHub Actions builds and publishes the application. Argo CD handles deployment by reading Git. The pipeline does not need a connection to the laptop or credentials for its Kubernetes cluster.

## What each tool contributes

- **GitHub:** stores the application, workflow, and deployment configuration.
- **GitHub Actions:** runs the build jobs on GitHub-hosted Ubuntu runners.
- **Docker:** creates an image containing the application and its .NET runtime.
- **GitHub Container Registry:** stores the image at `ghcr.io` so Kubernetes can download it.
- **Docker Desktop:** provides the local Linux container engine used by Minikube.
- **Minikube:** creates the local Kubernetes cluster. Docker Desktop's separate built-in Kubernetes cluster is not used.
- **Kubernetes:** manages the application's Pods and network Service.
- **Helm:** turns chart templates and values into Kubernetes resource definitions.
- **Argo CD:** compares the configuration in Git with the resources running in Kubernetes and synchronises them.

Both the application and Argo CD run in the local cluster. GitHub hosts the CI jobs and container registry; it does not host the running website.

## Files used

The [application source](../dotnet-azure-pipelines/src/Shipping.Web/) and [tests](../dotnet-azure-pipelines/tests/Shipping.Tests/) are reused from the .NET project. The original Azure pipeline remains a separate workflow for that project.

- [shipping-gitops.yml](../../.github/workflows/shipping-gitops.yml): the GitHub Actions pipeline.
- [Dockerfile](../dotnet-azure-pipelines/Dockerfile): builds and tests the application locally using a .NET SDK image, then creates a smaller runtime image.
- [Dockerfile.deploy](../dotnet-azure-pipelines/Dockerfile.deploy): creates the CI runtime image from already published application files.
- [Chart.yaml](chart/Chart.yaml): chart name and version.
- [values.yaml](chart/values.yaml): local image settings, one replica, and CPU/memory settings.
- [values-gitops.yaml](chart/values-gitops.yaml): registry image name and the tag selected for GitOps deployment.
- [deployment.yaml](chart/templates/deployment.yaml): Pod configuration, container image, resources, and health checks.
- [service.yaml](chart/templates/service.yaml): stable network access to the application inside the cluster.
- [application.yaml](argocd/application.yaml): repository, chart path, destination namespace, and Argo CD sync settings.
- [update-image.py](update-image.py): records the published image tag in Git using the GitHub API.

## 1. Prepare the local cluster

Docker Desktop must be running with Linux containers enabled. If it is paused, resume it before starting Minikube.

```powershell
docker info --format '{{.OSType}}'
```

The result should be `linux`.

Minikube and Helm were installed with Windows Package Manager:

```powershell
winget install --id Kubernetes.minikube --exact --source winget
winget install --id Helm.Helm --exact --source winget
```

Open a fresh terminal after installation. If an existing VS Code window still has the old PATH, refresh the terminal environment:

```powershell
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
```

Create a single-node cluster with two CPUs and 4 GB of memory:

```powershell
minikube start --driver=docker --cpus=2 --memory=4096
kubectl --context minikube get nodes
```

The node should show `Ready`. Minikube provides the cluster; `kubectl` sends commands to its Kubernetes API. The explicit `--context minikube` flag selects this cluster.

## 2. Deploy manually with Helm first

The first deployment was manual to establish that the image, chart, and application worked before adding automation. Run these commands from the repository root:

```powershell
docker build -t shipping-k8s:local ./CI-CD/dotnet-azure-pipelines
minikube image load shipping-k8s:local
helm lint ./CI-CD/kubernetes-helm/chart
helm upgrade --install shipping ./CI-CD/kubernetes-helm/chart --namespace shipping-lab --create-namespace --kube-context minikube --wait --timeout 3m
```

The Docker build runs tests and creates the image. `minikube image load` copies it into the cluster's image storage. Helm then creates the Deployment and Service in `shipping-lab`.

The chart starts one replica. A startup probe gives the application time to initialise, a readiness probe controls whether it receives Service traffic, and a liveness probe checks whether the container needs restarting. All three use `/health`.

These Helm commands describe the initial setup. Once Argo CD manages these resources, make deployment changes through Git instead of running Helm upgrades or uninstalling the release.

## 3. Install Argo CD

The verified installation used Argo CD **v3.6.6** in its own namespace:

```powershell
kubectl --context minikube create namespace argocd
kubectl --context minikube apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.6/manifests/install.yaml
kubectl --context minikube -n argocd get pods
```

The first installation downloads images, so Pods can initially show `ContainerCreating` or `Init`. All seven Pods reached `1/1 Running` in the verified setup. Server-side apply handles Argo CD's large custom resource definitions.

Open the dashboard through a separate terminal:

```powershell
kubectl --context minikube -n argocd port-forward svc/argocd-server 8085:443
```

Keep that terminal open and visit `https://localhost:8085`. The local installation uses a self-signed certificate. Sign in as `admin` using the initial password stored in the cluster:

```powershell
$encodedPassword = kubectl --context minikube -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}'
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encodedPassword))
```

The password is local setup information, not repository content. Change it through Argo CD's account settings after signing in.

## 4. Understand the pipeline YAML

The complete executable YAML is in [shipping-gitops.yml](../../.github/workflows/shipping-gitops.yml).

### Triggers

`push` starts the workflow for matching changes on `main`. `pull_request` validates matching proposed changes. `workflow_dispatch` allows a manual run from GitHub's Actions page.

The path filters cover the reused application, this Kubernetes project, and the workflow itself. Pushes that only change `chart/values-gitops.yaml` are excluded, so a deployment tag update does not create another build loop. Commits made with the workflow's `GITHUB_TOKEN` also normally do not trigger another push workflow.

### First job: test and build image

`runs-on: ubuntu-latest` selects a GitHub-hosted Linux runner. This is different from the self-hosted Windows runners used for the earlier direct Docker deployments.

`actions/checkout` downloads the source. `actions/setup-dotnet` installs the .NET 10 SDK. The next command restores packages, compiles the solution, and executes the tests:

```bash
dotnet test Shipping.sln -c Release
```

A failed test stops the remaining steps. On success, `dotnet publish --no-build` collects the application files from the Release build. The deployment Dockerfile copies those files into an ASP.NET runtime image; it does not compile another copy of the source.

`${{ github.sha }}` supplies the source commit ID as the image tag. For example:

```text
ghcr.io/aasritha-musunuri/shipping-k8s:25677f4f134ce76e399be35b20b906e4118fc9a2
```

This makes it possible to trace a deployment back to its source commit. The Docker labels also identify the repository and source revision.

On `main`, the job signs into `ghcr.io` with the automatically supplied `GITHUB_TOKEN`, pushes the image, and signs out. `packages: write` permits publishing. Pull requests do not publish images.

### Second job: update deployment image in Git

`needs: build` makes this job wait for a successful first job. Its condition permits deployment configuration updates only on `main`, outside pull requests.

The job has `contents: write` so `update-image.py` can change one tracked file. The script:

1. Checks that the image tag is a full Git commit ID.
2. Reads the current `values-gitops.yaml` from `main`.
3. Replaces its image tag with the published source commit ID.
4. Commits the change using the GitHub Contents API.

The source commit and the deployment configuration commit are different commits. The image is tagged with the source commit, not the later deployment commit. The API update includes the current file SHA, so a conflicting file change causes an error instead of being silently overwritten.

`contents: read` is the workflow default; write access is granted only to the jobs that need it. `persist-credentials: false` keeps checkout credentials out of the local Git configuration. No personal access token is stored in the project.

## 5. Connect Argo CD to Git

The published `shipping-k8s` package was confirmed **Public** in its package settings. Public pull access lets Kubernetes download the image without an image-pull secret.

After the first successful build populated `values-gitops.yaml`, the application definition was applied:

```powershell
kubectl --context minikube apply -f ./CI-CD/kubernetes-helm/argocd/application.yaml
```

This definition selects:

- Repository: `https://github.com/Aasritha-Musunuri/Devops.git`
- Branch: `main`
- Chart: `CI-CD/kubernetes-helm/chart`
- Destination: the cluster in which Argo CD itself runs
- Namespace: `shipping-lab`

Argo CD reads `values.yaml`, then overrides its local image settings with `values-gitops.yaml`. It renders Helm templates and applies the resulting resources; it does not create or upgrade a Helm release record.

Automatic sync deploys Git changes. `selfHeal` corrects changes to managed resources that differ from Git, while `prune` removes managed resources deleted from the desired configuration. These settings apply to this Argo CD application.

**Synced** means the managed resources match Git. **Healthy** means their reported Kubernetes health meets Argo CD's checks. The separate HTTP content check verifies the actual heading served by the application.

## 6. Verify an automatic update

The heading in `src/Shipping.Web/wwwroot/index.html` was changed from **made simple** to **made easy**, then pushed with commit `25677f4f134ce76e399be35b20b906e4118fc9a2`.

Both [workflow jobs passed](https://github.com/Aasritha-Musunuri/Devops/actions/runs/48742335525). Argo CD then returned to **Synced / Healthy**. The deployed image was checked with:

```powershell
kubectl --context minikube -n shipping-lab get deployment shipping -o jsonpath='{.spec.template.spec.containers[0].image}'
```

Its tag matched the source commit. The application was accessed through its Service:

```powershell
kubectl --context minikube -n shipping-lab port-forward service/shipping 8084:80
```

With that command running, a second terminal checked the returned HTML:

```powershell
(Invoke-WebRequest 'http://127.0.0.1:8084/' -UseBasicParsing -ErrorAction Stop).Content -match 'made easy'
```

The result was `True`, and the browser displayed the updated heading. The [screenshots](docs/EVIDENCE.md) show the successful pipeline, Argo CD status, and website before and after the deployment.

## The access issue encountered

During the rollout, the old Pod was replaced and its port-forward disconnected. Opening the website then produced `ERR_CONNECTION_REFUSED`. Restarting the port-forward restored access to the new Pod.

Port-forwarding is a local access session, not part of the application's deployment. Keep it running in its own terminal. Use a second terminal for checks. `Ctrl+C` ends the forwarding session without stopping the application in Kubernetes.

## Updates and rollback

For an application update, push the source change and follow the workflow, deployment tag commit, and Argo CD sync. Argo CD polls Git, so detection is not necessarily immediate.

To select an earlier version, commit a previous published image tag in `chart/values-gitops.yaml`. Argo CD then deploys that version. This is the Git-based rollback approach; a deliberate rollback drill has not yet been performed in this project.

After restarting the laptop, start Docker Desktop, run `minikube start`, and reopen the two port-forward sessions as needed. GitHub-hosted builds do not need the laptop, but the local cluster must be running for Argo CD to apply changes and for the website to be available.
