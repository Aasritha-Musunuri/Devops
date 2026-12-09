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

The Azure link requires access to the private project. Logs and artifacts follow the project's retention settings. The observations below were recorded from the screenshots shared during verification; the original PNG files have not yet been added to this repository.

## Build and test results

The stages view showed green checks for **Build and test** and **Deploy to local Docker**. The Tests tab showed:

```text
Total tests: 11
Passed:      11
Failed:       0
Others:       0
Pass rate: 100%
```

The run summary also showed one published artifact. The successful run was started manually on `main`. The YAML includes push and pull-request triggers, but these screenshots do not demonstrate a separate push-triggered or pull-request-triggered run.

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

## Browser check

The website screenshot showed `localhost:8083` with:

```text
Order amount:    Rs 499
Shipping charge: Rs 50
Total payable:   Rs 549
```

The application is bound to the laptop's loopback interface. This URL is for a local demonstration, not a public hosted demo.

## Image-to-commit check

The following command was run in PowerShell on the laptop:

```powershell
docker inspect dotnet-shipping --format '{{.Config.Image}}'
```

It returned:

```text
dotnet-shipping:2206ff675f4b7811dbd46b394b314ace1f026b3e
```

The tag matches the source commit for the successful pipeline run. Together with the successful deployment checks, this confirms which version was running during the demonstration.

## Warnings and limits

The run succeeded with four low-memory warnings on the local deployment agent. Reported memory use was roughly 95–97%. Close unused applications and browser tabs before another run; the warnings are not hidden or presented as test failures.

The successful replacement path was demonstrated. The rollback logic exists in the script, but a deliberate failed-deployment rollback test was not performed. No SAST, DAST, image-registry publishing, public hosting, Kubernetes, or Azure VM deployment is claimed.

## Screenshot files to preserve

Save the original images in `docs/screenshots/` using these names:

1. `01-stages.png`: both stages passing.
2. `02-tests.png`: all 11 tests passing.
3. `03-deployment.png`: the final deployment output and image tag.
4. `04-website.png`: the browser result for 499.
5. `05-image-tag.png`: the Docker inspection command and output.

No image links are embedded yet because those files are not present. Add the originals rather than recreating evidence. Crop out any tokens, account recovery details, payment information, or unrelated private content before publishing.
