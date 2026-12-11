# Deployment evidence

## Verified run

The [GitOps workflow](https://github.com/Aasritha-Musunuri/Devops/actions/runs/48742335525) built source commit `25677f4f134ce76e399be35b20b906e4118fc9a2` on 11 December 2026. Both jobs passed. Argo CD reported **Synced / Healthy**, and the Kubernetes Deployment used the image tagged with that commit. An HTTP check returned `True` for the updated heading, `made easy`.

## Screenshots

### Pipeline passed

Both jobs completed successfully after the heading change was pushed.

![GitHub Actions workflow with both jobs passed](screenshots/01-pipeline-success.png)

### Argo CD synchronised

The shipping application shows Healthy and Synced in the `shipping-lab` namespace.

![Argo CD showing the shipping application Healthy and Synced](screenshots/02-argocd-healthy.png)

### Before the update

The original website displayed "Shipping, made simple."

![Shipping website before the deployment](screenshots/03-shipping-before.png)

### After the update

The deployed website displays "Shipping, made easy." The application is reused from the .NET project, so its original Azure Pipelines badge is still visible; this deployment was performed through GitHub Actions and Argo CD.

![Shipping website after the automatic deployment](screenshots/04-shipping-after.png)

## Verification commands

```powershell
kubectl --context minikube -n argocd get application shipping
kubectl --context minikube -n shipping-lab get deployment shipping -o jsonpath='{.spec.template.spec.containers[0].image}'
```

With port-forwarding running in a separate terminal:

```powershell
(Invoke-WebRequest 'http://127.0.0.1:8084/' -UseBasicParsing -ErrorAction Stop).Content -match 'made easy'
```

Expected results: `Synced`, `Healthy`, image tag `25677f4f134ce76e399be35b20b906e4118fc9a2`, and `True`. These values record this deployment; later deployments can have different image tags and content.
