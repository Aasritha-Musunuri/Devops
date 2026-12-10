# Deployment verification

## Recorded run

- Date: **9 December 2026**.
- Organization: `aasritha-devops-lab`.
- Project: `dotnet-cicd-practice` (private).
- Pipeline: `Aasritha-Musunuri.Devops`.
- Run: `shipping-20261209.1`, build ID `1`.
- Source branch: `main`.
- Commit: `2206ff675f4b7811dbd46b394b314ace1f026b3e`.
- Commit message: `Rename .NET project folder to dotnet-azure-pipelines`.
- Result: **Succeeded**.

[Azure pipeline run](https://dev.azure.com/aasritha-devops-lab/dotnet-cicd-practice/_build/results?buildId=1&view=results)

[Source commit](https://github.com/Aasritha-Musunuri/Devops/commit/2206ff675f4b7811dbd46b394b314ace1f026b3e)

The run is in a private Azure DevOps project. Access is required to open it, and logs and artifacts follow the project's retention policy.

## Build and test results

The stages view showed green checks for **Build and test** and **Deploy to local Docker**. The Tests tab showed:

![Build and deployment stages completed successfully](screenshots/01-stages.png)

![Azure Pipelines test results showing 11 passed and zero failed](screenshots/02-tests.png)

```text
Total tests: 11
Passed:      11
Failed:       0
Others:       0
Pass rate: 100%
```

The run summary showed one published application artifact. The run was started manually on `main`; push and pull-request triggers are also configured in the YAML.

## Deployment output

The deployment job reported:

```text
Pool:  ShippingLocal
Agent: Aashree
```

The end of **Deploy and check website** showed:

```text
Deployed dotnet-shipping:2206ff675f4b7811dbd46b394b314ace1f026b3e at http://localhost:8083
Finishing: Deploy and check website
```

The step completed successfully. In `deploy.ps1`, this message is printed only after the new container passes the health endpoint, quote calculation, and webpage checks.

![Successful Docker deployment with the source commit as the image tag](screenshots/03-deployment.png)

## Browser check

The application at `localhost:8083` returned:

```text
Order amount:    Rs 499
Shipping charge: Rs 50
Total payable:   Rs 549
```

The application is bound to `127.0.0.1:8083` on the deployment host.

![Shipping calculator showing a 499 rupee order, 50 rupee shipping, and 549 rupee total](screenshots/04-website.png)

## Image-to-commit check

The following command was run in PowerShell on the laptop:

```powershell
docker inspect dotnet-shipping --format '{{.Config.Image}}'
```

It returned:

```text
dotnet-shipping:2206ff675f4b7811dbd46b394b314ace1f026b3e
```

The tag matches the source commit for the successful pipeline run. Together with the successful deployment checks, this confirms which version was running during verification.

![Docker inspection output matching the deployed source commit](screenshots/05-image-tag.png)

## Warnings and limits

The run succeeded with four low-memory warnings on the local deployment agent. Reported memory use was roughly 95–97%. Close unused applications and browser tabs before another run; the warnings are not hidden or presented as test failures.

Container replacement and post-deployment checks passed. Rollback is implemented in the script; a deliberate rollback failure test is not included in this verification.
