# Shipping Quote: .NET with Azure Pipelines

## Project overview

This is the second delivery toolchain for the same shipping-calculator application. The first version uses Java, Maven, and GitHub Actions. This version uses C#, ASP.NET Core, NuGet, and Azure Pipelines.

The Java and .NET versions use the same webpage and shipping rules, making the two build and deployment toolchains easier to compare. Orders below Rs 500 have Rs 50 shipping. Orders of Rs 500 or more have free shipping. The backend validates the amount and returns the quote; the webpage displays it.

This project uses **modern .NET 10**, not the Windows-only .NET Framework. The application runs as a Linux container through Docker Desktop. 

## Where the code and application live

The code is in the public GitHub repository `Aasritha-Musunuri/Devops`, under `CI-CD/dotnet-azure-pipelines`. Azure DevOps connects to that repository through the Azure Pipelines GitHub integration.

Azure DevOps organizes the pipeline in:

- Organization: `aasritha-devops-lab`.
- Private project: `dotnet-cicd-practice`.
- Local agent pool: `ShippingLocal`.
- Registered deployment agent: `Aashree`.

The Build stage runs on a Microsoft-hosted Ubuntu agent. The Deploy stage runs on the laptop's Windows Azure Pipelines agent. Docker Desktop supplies the Linux engine that runs the application container.

```text
GitHub repository
        |
        v
Azure Pipelines: Build stage, Microsoft-hosted Ubuntu
  Checkout -> .NET SDK -> restore -> build -> tests -> publish
        |
        | application artifact from this run
        v
Azure Pipelines: Deploy stage, laptop's Windows agent
  Download -> runtime image -> replace container -> verify
        |
        v
Docker Desktop: Linux application container
        |
        v
http://localhost:8083 on the laptop
```

Deployment uses a local Windows host with Docker Desktop. Azure DevOps runs the pipeline; the application container runs on the local host.

Docker binds the application to `127.0.0.1:8083` on the deployment host and forwards requests to port 8080 inside the container.

## The files

- `src/Shipping.Web/Program.cs`: starts ASP.NET Core, serves static files, and maps the API endpoints.
- `src/Shipping.Web/ShippingCalculator.cs`: contains the shipping calculation.
- `src/Shipping.Web/wwwroot/index.html`: the reused webpage, styles, and JavaScript.
- `src/Shipping.Web/Shipping.Web.csproj`: application build settings and target framework.
- `tests/Shipping.Tests/ShippingTests.cs`: calculation and HTTP tests.
- `tests/Shipping.Tests/Shipping.Tests.csproj`: test dependencies and reference to the web project.
- `Shipping.sln`: groups the app and tests for solution-wide commands.
- `Dockerfile`: builds a local image from source and runs the tests.
- `Dockerfile.deploy`: packages the application already published by CI.
- `deploy.ps1`: replaces the local Docker container and checks the application.
- `azure-pipelines.yml`: declares the build and deployment stages.
- `.gitignore` and `.dockerignore`: exclude generated and unnecessary files.

`bin` and `obj` are generated during .NET builds. They are not handwritten source and should not be committed. The Azure YAML stays in the project folder; unlike GitHub Actions, Azure Pipelines can be configured to read a YAML file at a selected repository path.

## How the application handles a request

1. The browser loads the HTML page.
2. Entering 499 and submitting the form sends `GET /api/shipping?amount=499`.
3. `Program.cs` checks that there is one valid, non-negative integer amount.
4. `ShippingCalculator.ShippingCharge` returns 50.
5. ASP.NET Core returns JSON containing amount 499, shipping 50, and total 549.
6. The browser updates the order summary.

`GET /health` returns `{"status":"ok"}`. Invalid amounts return 400, unknown paths return 404, and a POST to the quote endpoint returns 405. These responses are checked by the tests.

## What restore, build, test, and publish mean

**NuGet** manages .NET packages. The test project declares xUnit, the test SDK, and ASP.NET Core's testing package in its `.csproj`. `dotnet restore` resolves and downloads those packages.

**Build** compiles the C# application and tests. **Test** executes the automated checks. **Publish** collects the files needed to run the application, including its DLL, runtime configuration, dependency information, and static website files.

For comparison, Maven coordinates these activities in the Java project and produces a JAR. Here the `dotnet` CLI coordinates them and produces a published application folder. The published app still needs a compatible .NET runtime, supplied by the Docker runtime image.

The CI commands are:

```powershell
dotnet restore Shipping.sln
dotnet build Shipping.sln -c Release --no-restore
dotnet test Shipping.sln -c Release --no-build --logger trx --results-directory <test-results-folder>
dotnet publish src/Shipping.Web/Shipping.Web.csproj -c Release --no-build -o <published-application-folder>
```

The angle-bracket values above describe directories supplied by the pipeline; replace them before using these commands manually. `Release` selects the release build configuration. `--no-restore` and `--no-build` avoid repeating successful earlier work. TRX is the test-result format Azure Pipelines imports into its Tests tab.

There are 11 tests: four shipping-value cases, rejection of a negative amount, and six HTTP tests for the page, health, quote responses, invalid input, unknown routes, and POST rejection. These are functional tests, not security scans or load tests.

## Azure DevOps configuration

The Azure DevOps organization contains a private project connected to `Aasritha-Musunuri/Devops`. The Azure Pipelines GitHub App has access to the `Devops` repository.

The pipeline uses GitHub as its source and reads this existing YAML file from `main`:

```text
/CI-CD/dotnet-azure-pipelines/azure-pipelines.yml
```

The source folder is `dotnet-azure-pipelines`. The artifact, image, and container are named `dotnet-shipping`. The YAML uses the source folder for checkout paths and the artifact name for the build-to-deploy handoff.

The self-hosted pool `ShippingLocal` is configured in Organization settings. Auto-provisioning the pool in projects makes the pool available there; it is different from authorizing every pipeline to use it.

## Registering the local Azure agent

The Azure Pipelines agent is separate from the GitHub Actions runner used by Java. They connect to different orchestration services and cannot accept each other's jobs.

The Windows x64 Azure Pipelines agent is installed in `$env:USERPROFILE\azure-pipelines-agent` and registered through `config.cmd`.

The registration choices were:

- Server URL: `https://dev.azure.com/aasritha-devops-lab`.
- Authentication: PAT entered directly in the terminal, never committed.
- Token scope used for registration: Agent Pools, Read & manage.
- Pool: `ShippingLocal`.
- Agent name: `Aashree`.
- Work directory: the default `_work`.
- Run as a Windows service: No.
- Configure automatic Windows sign-in: No.

Start the agent with `run.cmd` and wait for `Listening for Jobs`. The agent executes deployment commands; Docker runs the application container.

The work directory contains generated checkouts and downloaded artifacts. Make source changes in the normal project folder, not inside the agent's checkout. Tokens and agent credential files stay outside the source repository.

## Reading azure-pipelines.yml

### Run name, triggers, and filters

```yaml
name: shipping-$(Date:yyyyMMdd).$(Rev:r)
```

This creates a date-and-revision run name such as `shipping-20261209.1`. It is not the application version.

`trigger` selects pushes to `main` that change this project directory. A merge into `main` produces a push to that branch and can trigger the same process. `pr` selects pull requests targeting `main` and changing that directory. The GitHub integration must be connected for those events to reach Azure Pipelines.

The recorded first run was started manually on `main`. Push and pull-request triggers are configured in the YAML.

### Parameters and variables

The `localAgentPool` parameter defaults to `ShippingLocal`. It supplies the pool name for deployment. Variables hold the project directory and `Release` configuration.

`$(projectDirectory)` is an Azure macro expanded for a task. `${{ parameters.localAgentPool }}` is a template expression expanded when Azure prepares the pipeline. `$(Build.SourceVersion)` is the checked-out source commit SHA, used as the image tag.

### Build stage

The stage contains the `BuildShipping` job, using `vmImage: ubuntu-latest`. It has a 15-minute timeout.

1. `checkout: self` retrieves the selected GitHub source. `persistCredentials: false` avoids keeping checkout credentials configured afterward.
2. `UseDotNet@2` makes the .NET 10 SDK available on the agent.
3. A script restores NuGet dependencies.
4. A script builds the solution without repeating restore.
5. A script runs the tests without repeating build and writes TRX results.
6. `PublishTestResults@2` imports those reports into Azure's Tests tab. `succeededOrFailed()` allows report publication after an earlier step fails. Missing or failed test results cause this task to fail rather than silently reporting success.
7. `dotnet publish` collects the release application's runnable files without compiling again.
8. `PublishPipelineArtifact@1` saves the published folder as `dotnet-shipping`.

Each script's `workingDirectory` points to the .NET project directory. Artifact staging is a separate output directory provided by Azure. A pipeline artifact transfers build output between jobs; it is different from a NuGet package feed.

### Deploy stage

```yaml
dependsOn: Build
condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'), ne(variables['Build.Reason'], 'PullRequest'))
```

Deployment waits for Build, requires success, requires `main`, and excludes pull requests. A manual run on `main` can deploy. Failed builds and PR runs do not proceed to this deployment stage.

The `DeployShipping` job selects `ShippingLocal`, with a demand that the agent OS is Windows. It also has a 15-minute timeout.

It checks out the deployment files and uses `DownloadPipelineArtifact@2` with `buildType: current`. This downloads the published application from the same pipeline run, not an arbitrary latest build. The files go under `$(Pipeline.Workspace)/dotnet-shipping`.

`PowerShell@2` invokes `deploy.ps1`, passing the artifact directory and commit SHA. The script is executed on the laptop agent, where Docker Desktop is available. Azure's PowerShell task handles script execution for this job.

## What happens during deployment

`Dockerfile.deploy` starts from Microsoft's ASP.NET Core 10 runtime image, copies the published application into `/app`, sets port 8080, selects the built-in non-root user, and starts `dotnet Shipping.Web.dll`.

It does not restore packages or recompile the application. CI already published the tested files. A new Docker image is built around those files on the laptop. The image is stored in the deployment host's local Docker engine.

`deploy.ps1` performs the replacement:

1. Finds Docker and checks that the published DLL exists.
2. Verifies that Docker is using the Linux engine.
3. Builds `dotnet-shipping:<commit-SHA>` and attaches a revision label.
4. Renames an existing `dotnet-shipping` container to a backup name and stops it.
5. Starts the new container with host mapping `127.0.0.1:8083:8080` and restart policy `unless-stopped`.
6. Retries the health endpoint, then checks the quote for 499 and the webpage form.
7. Removes the old backup container once the checks pass.

If replacement or verification fails, the script attempts to remove the failed new container and restore the previous one. This rollback path is implemented but was not deliberately failure-tested in this exercise.

The runtime image and container are different things. The image packages the published app and runtime; the container is the running instance. Port 8080 is inside the container. Port 8083 is on the laptop. Binding to `127.0.0.1` restricts access to that laptop.

There is a short interruption while containers are replaced. This is not a rolling or zero-downtime deployment. The YAML does not implement a deployment lock, so avoid overlapping runs targeting this same container. Old image tags are not automatically cleaned up.

## Local build and verification

The application was built and checked locally before the Azure pipeline was connected. The local Docker build ran all 11 tests.

From the project directory, the commands were:

```powershell
docker build -t dotnet-shipping:local .
docker run -d --name dotnet-shipping -p 127.0.0.1:8083:8080 dotnet-shipping:local
```

Do not repeat `docker run` with the same container name if it already exists. Rebuilding is needed after source or Dockerfile changes, not each time the application is opened. The local `Dockerfile` uses a multi-stage source build; the deployment Dockerfile uses the published pipeline artifact.

Useful inspection commands:

```powershell
docker ps --filter name=dotnet-shipping
docker images dotnet-shipping
docker logs dotnet-shipping
Invoke-RestMethod 'http://localhost:8083/api/shipping?amount=499'
```

The logs showed the server listening on port 8080 inside the container. `Hosting environment: Production` describes an ASP.NET configuration mode, not a claim of production cloud hosting. A 400 response for a negative amount was expected. The browser's missing favicon returned 404 without affecting the calculator.

## Verified deployment

Run **shipping-20261209.1** passed both stages on 9 December 2026. The Tests tab reported 11 passed and zero failed. The application artifact was published, downloaded by `Aashree`, packaged, and deployed.

The deployed image tag was:

```text
dotnet-shipping:2206ff675f4b7811dbd46b394b314ace1f026b3e
```

The terminal inspection matched the pipeline commit, and the webpage showed Rs 499 plus Rs 50 shipping equals Rs 549. [The evidence record](docs/EVIDENCE.md) includes the run URL, observations, warnings, and screenshot filenames.

The run succeeded with low-memory warnings on the deployment host. Available memory was below 5% during parts of the job.

## Deployment requirements

Docker Desktop must be running in Linux container mode, and the Azure Pipelines agent must be online for new deployments. An existing application container can continue running after the agent stops. The deployment host and Docker engine must remain available to serve requests.

The Azure run link requires access to the private project. Logs and artifacts follow the configured retention policy; the evidence record preserves the verified run details.

## Running the pipeline again

Start Docker Desktop, then use a separate terminal for the agent:

```powershell
cd "$env:USERPROFILE\azure-pipelines-agent"
.\run.cmd
```

If the agent is already listening in another terminal, leave it there instead of starting another copy. Do not share its credentials. Use a different terminal for Docker inspection commands.

In Azure DevOps, open the project, then Pipelines and this pipeline. Run it on `main` and watch Build finish before Deploy begins. Check the webpage after success and compare the image tag to the new run's source commit:

```powershell
docker inspect dotnet-shipping --format '{{.Config.Image}}'
Invoke-RestMethod 'http://localhost:8083/health'
Invoke-RestMethod 'http://localhost:8083/api/shipping?amount=499'
```

If deployment waits, check agent connectivity, pool name, Windows capability, and pipeline authorization. If Docker commands fail, check Desktop's engine. If replacement fails, inspect the task output and container logs before rebuilding. Stopping the agent prevents new jobs but does not stop an already running container. Stopping Docker or the laptop makes the website unavailable.

## Complete pipeline YAML

This is the pipeline configuration used for the recorded deployment. The executable source is [azure-pipelines.yml](azure-pipelines.yml); use that file when configuring Azure DevOps. If the pipeline changes later, update this explanation and snapshot with it.

```yaml
name: shipping-$(Date:yyyyMMdd).$(Rev:r)

trigger:
  branches:
    include: [main]
  paths:
    include: [CI-CD/dotnet-azure-pipelines/**]

pr:
  branches:
    include: [main]
  paths:
    include: [CI-CD/dotnet-azure-pipelines/**]

parameters:
  - name: localAgentPool
    type: string
    default: ShippingLocal

variables:
  projectDirectory: CI-CD/dotnet-azure-pipelines
  buildConfiguration: Release

stages:
  - stage: Build
    displayName: Build and test
    jobs:
      - job: BuildShipping
        pool:
          vmImage: ubuntu-latest
        timeoutInMinutes: 15
        steps:
          - checkout: self
            persistCredentials: false

          - task: UseDotNet@2
            displayName: Set up .NET 10
            inputs:
              packageType: sdk
              version: 10.0.x

          - script: dotnet restore Shipping.sln
            displayName: Restore NuGet packages
            workingDirectory: $(projectDirectory)

          - script: dotnet build Shipping.sln -c $(buildConfiguration) --no-restore
            displayName: Build application and tests
            workingDirectory: $(projectDirectory)

          - script: dotnet test Shipping.sln -c $(buildConfiguration) --no-build --logger trx --results-directory "$(Agent.TempDirectory)/shipping-tests"
            displayName: Run calculator and website tests
            workingDirectory: $(projectDirectory)

          - task: PublishTestResults@2
            displayName: Save test results
            condition: succeededOrFailed()
            inputs:
              testResultsFormat: VSTest
              testResultsFiles: '*.trx'
              searchFolder: $(Agent.TempDirectory)/shipping-tests
              failTaskOnFailedTests: true
              failTaskOnMissingResultsFile: true

          - script: dotnet publish src/Shipping.Web/Shipping.Web.csproj -c $(buildConfiguration) --no-build -o "$(Build.ArtifactStagingDirectory)/shipping"
            displayName: Publish tested application
            workingDirectory: $(projectDirectory)

          - task: PublishPipelineArtifact@1
            displayName: Save application artifact
            inputs:
              targetPath: $(Build.ArtifactStagingDirectory)/shipping
              artifact: dotnet-shipping

  - stage: Deploy
    displayName: Deploy to local Docker
    dependsOn: Build
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'), ne(variables['Build.Reason'], 'PullRequest'))
    jobs:
      - job: DeployShipping
        pool:
          name: ${{ parameters.localAgentPool }}
          demands:
            - Agent.OS -equals Windows_NT
        timeoutInMinutes: 15
        steps:
          - checkout: self
            persistCredentials: false

          - task: DownloadPipelineArtifact@2
            displayName: Download tested application
            inputs:
              buildType: current
              artifactName: dotnet-shipping
              targetPath: $(Pipeline.Workspace)/dotnet-shipping

          - task: PowerShell@2
            displayName: Deploy and check website
            inputs:
              targetType: filePath
              filePath: $(Build.SourcesDirectory)/CI-CD/dotnet-azure-pipelines/deploy.ps1
              arguments: '-ArtifactDirectory "$(Pipeline.Workspace)/dotnet-shipping" -ImageTag "$(Build.SourceVersion)"'
              workingDirectory: $(Build.SourcesDirectory)
```
