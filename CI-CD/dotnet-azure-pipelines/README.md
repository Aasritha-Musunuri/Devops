# Shipping Quote with .NET and Azure Pipelines

The same shipping calculator as the Java project, with an ASP.NET Core backend. The webpage and rules are shared across the exercises so the focus stays on the build and deployment tools.

Orders below Rs 500 have a Rs 50 shipping charge. Orders of Rs 500 or more have free shipping. Amounts must be non-negative whole rupees.

## Verified pipeline run

The first complete Azure Pipelines run passed on **9 December 2026**:

- Run: **shipping-20261209.1**.
- Both stages passed: **Build and test** and **Deploy to local Docker**.
- Tests: **11 passed, 0 failed**.
- One application artifact published.
- Deployed image: `dotnet-shipping:2206ff675f4b7811dbd46b394b314ace1f026b3e`.
- Website checked at `http://localhost:8083`: Rs 499 order, Rs 50 shipping, Rs 549 total.

[Open the Azure run](https://dev.azure.com/aasritha-devops-lab/dotnet-cicd-practice/_build/results?buildId=1&view=results) — this project is private, so access is required.

[Read the setup and pipeline walkthrough](WALKTHROUGH.md). [Read the recorded verification results](docs/EVIDENCE.md).

## Project reference

- [Pipeline YAML](azure-pipelines.yml): build, test, artifact publication, and local deployment stages.
- [Walkthrough with the full YAML and explanations](WALKTHROUGH.md): setup, commands, agent configuration, and deployment flow.
- [Local Dockerfile](Dockerfile): build and test from source.
- [Deployment Dockerfile](Dockerfile.deploy): package the application published by CI.
- [PowerShell deployment script](deploy.ps1): replace the container, check the application, and attempt rollback on failure.
- [C# application](src/Shipping.Web/Program.cs) and [shipping calculation](src/Shipping.Web/ShippingCalculator.cs).
- [Automated tests](tests/Shipping.Tests/ShippingTests.cs).
- [Evidence record](docs/EVIDENCE.md) and [screenshot folder](docs/screenshots/).

The evidence record lists filenames for the screenshots. The original images will be added separately; no screenshot links are embedded until the files are available.

## Run locally with Docker

Open this folder in PowerShell, with Docker Desktop running in Linux container mode:

```powershell
docker build -t dotnet-shipping:local .
docker run -d --name dotnet-shipping -p 127.0.0.1:8083:8080 dotnet-shipping:local
```

Open http://localhost:8083 on the same computer. Java uses port 8082, so both versions can run together. Try 499 and 500 and compare their results.

The Docker build restores NuGet packages, runs the tests, and publishes the application. The final image contains the ASP.NET runtime and published application and runs as a non-root user. This is modern .NET 10, not .NET Framework.

To run just the tests through Docker, without installing the SDK on Windows:

```powershell
docker run --rm --mount "type=bind,source=$($PWD.Path),target=/workspace" -w /workspace mcr.microsoft.com/dotnet/sdk:10.0 dotnet test Shipping.sln -c Release
```

Expected result: 11 passed, 0 failed. The first run downloads NuGet packages. Test runs and builds can create `bin` and `obj` folders locally; those are generated output and are ignored by Git.

```powershell
docker logs dotnet-shipping
docker stop dotnet-shipping
docker rm dotnet-shipping
```

To apply source changes, rebuild the image and replace the container. Choose another host port if 8083 is already in use.

## With the .NET 10 SDK installed

```powershell
dotnet restore Shipping.sln
dotnet build Shipping.sln -c Release --no-restore
dotnet test Shipping.sln -c Release --no-build
dotnet run --project src/Shipping.Web --urls http://localhost:8083
```

## Files

- `src/Shipping.Web/Program.cs`: web endpoints and input validation.
- `src/Shipping.Web/ShippingCalculator.cs`: the shipping rule.
- `src/Shipping.Web/wwwroot/index.html`: the reused webpage.
- `tests/Shipping.Tests/`: calculation and HTTP tests.
- `Shipping.sln`: groups the application and test projects.
- `Dockerfile`: builds and tests from source for local practice.
- `Dockerfile.deploy`: packages an application already published by CI.
- `deploy.ps1`: replaces the local container and checks the website.
- `azure-pipelines.yml`: Azure Pipelines build and deployment stages.

## Pipeline setup

The pipeline is connected to the GitHub repository through Azure DevOps. The steps below describe how to reproduce that setup.

In the private Azure DevOps project, choose **Pipelines > New pipeline > GitHub**, select the `Devops` repository, then choose **Existing Azure Pipelines YAML file** and `/CI-CD/dotnet-azure-pipelines/azure-pipelines.yml` on `main` after the files are pushed.

The Build stage uses the free Microsoft-hosted Ubuntu allocation. It restores packages, compiles, runs tests, and saves the published application as a pipeline artifact. Stay within the organization's free limits; do not purchase extra parallel jobs for this exercise.

The Deploy stage requires an Azure Pipelines Windows self-hosted agent in an agent pool named `ShippingLocal`. The existing GitHub Actions runner cannot accept Azure Pipelines jobs. Register an Azure agent separately, keep its credentials private, and authorize only this pipeline to use its pool. Keep Docker Desktop running in Linux mode.

After a successful build on `main`, deployment downloads the artifact from the same run and creates a Docker image tagged with the source commit. It does not rebuild the C# source. The script replaces the `dotnet-shipping` container on port 8083 and checks `/health`, the page, and the quote API. It attempts to restore the previous container if those checks fail. Pull requests do not deploy.

The pool and pipeline were configured and the full deployment passed in the run recorded above. Multiple concurrent deployment runs must be avoided while using the same local container and port. A recorded success does not mean the laptop, agent, or Docker is always running.

## API

```text
GET /health                    -> {"status":"ok"}
GET /api/shipping?amount=499    -> {"amount":499,"shipping":50,"total":549}
GET /api/shipping?amount=500    -> {"amount":500,"shipping":0,"total":500}
```

Invalid amounts return HTTP 400. Unknown paths return 404 and POST requests to the quote endpoint return 405. No orders are stored and no payments are taken.
