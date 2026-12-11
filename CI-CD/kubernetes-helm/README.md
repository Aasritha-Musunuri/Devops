# Shipping application on Kubernetes

This project reuses the [.NET shipping application](../dotnet-azure-pipelines/) and deploys it to a local Minikube cluster using Helm.

GitHub Actions builds and tests the application, publishes its Docker image, and records the image tag in Git. Argo CD watches that configuration and deploys it to Kubernetes.

Read the [walkthrough](WALKTHROUGH.md) for the complete setup, pipeline YAML explanation, and deployment verification. The [deployment evidence](docs/EVIDENCE.md) includes the pipeline, Argo CD, and before-and-after website screenshots.

## Local deployment

Run these commands from the repository root with Docker Desktop and Minikube running.

Build the application image. The existing Dockerfile restores dependencies, runs tests, and publishes the application before creating the runtime image.

```powershell
docker build -t shipping-k8s:local ./CI-CD/dotnet-azure-pipelines
```

Load the image into Minikube. Its image storage is separate from Docker Desktop's application images.

```powershell
minikube image load shipping-k8s:local
```

Validate the chart, then deploy it in a separate namespace.

```powershell
helm lint ./CI-CD/kubernetes-helm/chart
helm upgrade --install shipping ./CI-CD/kubernetes-helm/chart --namespace shipping-lab --create-namespace --kube-context minikube --wait --timeout 3m
kubectl --context minikube -n shipping-lab get pods,services
```

Forward a local port to the Service. Keep this terminal running while opening the website at http://localhost:8084.

```powershell
kubectl --context minikube -n shipping-lab port-forward service/shipping 8084:80
```

## Chart files

- `Chart.yaml` identifies the Helm chart and its version.
- `values.yaml` contains the image, replica count, and resource settings.
- `templates/deployment.yaml` defines the application Pods and health checks.
- `templates/service.yaml` gives the Pods a stable network endpoint inside the cluster.

One replica keeps the initial lab small. Readiness checks control when a Pod receives traffic, and liveness checks let Kubernetes restart an unhealthy container.

## GitOps pipeline

The [GitHub Actions workflow](../../.github/workflows/shipping-gitops.yml) tests the application, publishes it, builds a runtime image from the published files, and pushes that image to GitHub Container Registry. Each image uses the source commit SHA as its tag. Pull requests build and test without publishing or deploying.

After publishing, `update-image.py` records the image tag in `chart/values-gitops.yaml` on `main`. The workflow excludes pushes that only change that file, preventing a build loop. Repository branch rules must allow this workflow's deployment commit; otherwise the update fails rather than bypassing protection.

The [Argo CD application](argocd/application.yaml) watches the chart on `main`. It uses `values-gitops.yaml` to override the local image settings. Automatic sync applies Git changes; self-heal restores managed resources if they drift. Once Argo CD manages the application, make changes in Git rather than running Helm upgrades against the same resources.

### Connect Argo CD

1. Push the chart and workflow to GitHub and wait for the first successful workflow run.
2. Open **Package settings** for `shipping-k8s` and check its visibility. It must be **Public** for this setup; if it already is, no change is needed. Package visibility is separate from repository visibility.
3. Confirm `values-gitops.yaml` in GitHub contains a commit SHA rather than `pending-first-build`.
4. Apply the application definition:

```powershell
kubectl --context minikube apply -f ./CI-CD/kubernetes-helm/argocd/application.yaml
kubectl --context minikube -n argocd get applications
kubectl --context minikube -n shipping-lab get pods
```

Argo CD adopts the existing Deployment and Service with the same names. Keep the existing Helm release record for reference, but do not run `helm uninstall shipping`: it would delete resources now managed by Argo CD. Argo CD renders the Helm templates; it does not run Helm release upgrades.

### Verify a change

Change a visible heading in the shipping application's HTML and push it to `main`. Check the workflow, the deployment commit, and Argo CD's **Synced / Healthy** status. Argo CD polls Git, so detection can take a few minutes. Refresh the application page after the new Pod is ready; restart port-forwarding if it disconnected when the previous Pod was replaced.

```powershell
kubectl --context minikube -n shipping-lab get deployment shipping -o jsonpath='{.spec.template.spec.containers[0].image}'
```

Compare the running image tag with the source commit shown by the workflow. To roll back, restore a previous published image tag in `values-gitops.yaml` in Git. Argo CD then applies that version.

## Verified deployment

On 11 December 2026, changing the website heading from "made simple" to "made easy" triggered the GitOps workflow. Both jobs passed, Argo CD reported **Synced / Healthy**, and the Kubernetes Deployment referenced the new commit-tagged image. An HTTP request through the local port-forward confirmed that the server returned the updated heading.

- [Workflow run](https://github.com/Aasritha-Musunuri/Devops/actions/runs/48742335525)
- Source commit: `25677f4f134ce76e399be35b20b906e4118fc9a2`
- Image: `ghcr.io/aasritha-musunuri/shipping-k8s:25677f4f134ce76e399be35b20b906e4118fc9a2`
- Deployment: `shipping` in namespace `shipping-lab`

The port-forward disconnected when the old Pod was replaced. Restarting it restored local access; no application redeployment was needed.

See [deployment evidence](docs/EVIDENCE.md) for screenshot filenames and verification commands.
