# Java CI/CD: from source code to a running website

## 1. What this project does

The task was to build a CI/CD pipeline for a Java application using Maven.

The application is a shipping calculator. Enter an order amount in its webpage:

- Below Rs 500: shipping costs Rs 50.
- Rs 500 or more: shipping is free.
- Negative amounts, decimals, and invalid values are rejected.

For an order of Rs 499, the website shows Rs 50 shipping and Rs 549 total. For Rs 500, it shows free shipping and Rs 500 total. It is a practice application, with no payment processing or database.

The important part of the exercise is the delivery process. A change in GitHub triggers a build, automated tests, packaging, and deployment. The pipeline also checks that the deployed application responds correctly.

## 2. What CI and CD mean here

**Continuous integration (CI)** checks changes automatically: compile the code, run tests, and create a usable build output. A passing compilation alone is not enough; the tests must pass too.

**Continuous delivery** means keeping a tested version ready for release, possibly with a manual deployment decision. **Continuous deployment** automatically deploys eligible changes after the checks pass.

Our pipeline implements automatic deployment to a local practice environment. A qualifying push to `main` runs CI and then CD, provided the laptop's runner is online. Pull requests run CI without local deployment.

## 3. Where everything runs

There are two runner machines and one application container involved:

1. **GitHub-hosted Ubuntu runner:** a temporary machine provided by GitHub. It compiles Java, runs the tests, and uploads the JAR and reports.
2. **Windows self-hosted runner:** the runner program installed on the laptop. It receives the deployment job, downloads the tested JAR, and executes the deployment script.
3. **Linux application container:** Docker Desktop runs this container on the laptop. The container contains the Java runtime and JAR and keeps serving the website after the deployment job finishes.

Both runner types are part of **GitHub Actions**. A self-hosted runner is not an alternative pipeline platform. It is another machine on which GitHub Actions executes a job.

The deployment runner runs on Windows; the application runs in a Linux container using Docker Desktop's Linux engine. We did not install a runner inside WSL Ubuntu for this project.

```text
GitHub repository: Aasritha-Musunuri/Devops
                    |
                    | qualifying push to main
                    v
GitHub-hosted Ubuntu runner
  Checkout -> Java 21 -> Maven build -> 11 tests -> JAR checks
                    |
                    | upload tested JAR as a workflow artifact
                    v
GitHub Actions artifact storage
                    |
                    | download artifact from the same workflow run
                    v
Windows self-hosted runner on the laptop
  Build runtime image -> replace container -> check website
                    |
                    v
Docker Desktop: Linux container
  Java server listening on container port 8080
                    |
                    | 127.0.0.1:8082 maps to container port 8080
                    v
Browser on the laptop: http://localhost:8082
```

### Why use the laptop as the server?

We did not have an Azure subscription or remote hosting environment configured for this exercise. The laptop already had Docker Desktop, so it provided a practical deployment destination without provisioning a cloud server.

A server is a program or machine serving requests. It does not have to be a cloud virtual machine. Here, the Java HTTP server responds to browser requests, and the laptop hosts the container running it.

This does not mean cloud deployment is impossible without Azure. A company server, another cloud provider, or another hosting service could be used. We selected local deployment to practice the complete pipeline with the environment available.

`localhost` means the computer making the request. An interviewer opening `localhost:8082` on their computer will not reach this laptop. Our port binding uses `127.0.0.1`, so the application is available only on the laptop itself.

## 4. The files and their roles

Paths below are relative to the GitHub repository root:

```text
.github/workflows/java-maven.yml   Pipeline definition
CI-CD/java-maven/
  pom.xml                         Maven project configuration
  README.md                       Build and run instructions
  WALKTHROUGH.md                  This explanation
  Dockerfile                      Local build from source
  Dockerfile.deploy               Runtime image from the CI-built JAR
  deploy.ps1                      Container deployment and verification
  .gitignore                      Excludes generated Java output
  .dockerignore                   Excludes unnecessary Docker build files
  src/main/java/in/aasrithasworld/shipping/
    App.java                      Entry point
    ShippingCalculator.java       Shipping rule
    ShippingServer.java           HTTP routes and responses
  src/main/resources/web/
    index.html                    HTML, CSS, and browser JavaScript
  src/test/java/in/aasrithasworld/shipping/
    ShippingCalculatorTest.java    Five calculation tests
    ShippingServerTest.java        Six HTTP tests
  target/                         Generated build output; not committed
```

The `actions-runner` directory at the workspace root is installed tooling, not application source. Its working directory contains a separate checkout downloaded by the runner. Runner registration files and credentials must stay out of Git. The root `.gitignore` excludes `actions-runner/` and `.deployment/`.

GitHub requires workflow files under `.github/workflows` at the repository root. That is why the YAML is outside the Java project directory.

## 5. The Java application, without assuming Java knowledge

### App.java

This is the entry point, similar to `Main` in C#.

- With an amount argument, such as `499`, it prints a quote and exits. This preserves our original terminal example.
- Without arguments, it starts the HTTP server. It uses port 8080 unless the `PORT` environment variable supplies another value.

### ShippingCalculator.java

This contains the business rule. The browser does not decide whether shipping is free; the Java backend does that. Both the terminal and website use this same calculation.

### ShippingServer.java

This uses the HTTP server included with the JDK. It is not a Spring Boot application and does not need Tomcat installed separately.

The routes are:

- `GET /`: returns the webpage packaged inside the JAR.
- `GET /health`: returns `{"status":"ok"}` to indicate the HTTP server responds.
- `GET /api/shipping?amount=499`: returns `{"amount":499,"shipping":50,"total":549}`.
- An invalid amount returns HTTP 400. Unknown paths return 404. Unsupported HTTP methods return 405.

`send(...)` in this file is our helper method, not a deployment command. It sets the HTTP response headers and status code, converts the response text to UTF-8 bytes, and writes those bytes to the browser.

### index.html

HTML provides the form, CSS controls the appearance, and JavaScript sends a request to `/api/shipping` when an amount is submitted. The Java backend returns JSON, and the page displays that result.

For Rs 499, the request travels like this:

```text
Browser form -> GET /api/shipping?amount=499
             -> Java validates input
             -> ShippingCalculator returns 50
             -> JSON response includes total 549
             -> Browser updates the summary
```

## 6. Java, Maven, dependencies, and the build

**Java** is the programming language. **JDK** means Java Development Kit: it provides development tools such as the compiler as well as a Java runtime. **JRE** means Java Runtime Environment: it provides what is needed to execute Java code. The deployment image uses a runtime rather than a full Maven build environment.

**Maven is a build and dependency-management tool.** Calling it only a package manager misses part of its role. It downloads dependencies and runs build lifecycle steps such as compilation, testing, and packaging.

For a C# comparison, `pom.xml` plays a role similar to project/build configuration in a `.csproj` file. Maven's dependency management is comparable to part of what NuGet does, while its lifecycle coordinates build steps too. It is not an exact one-to-one replacement for a single .NET tool.

### What is in pom.xml?

- `groupId`: `in.aasrithasworld`, the project's namespace-style identifier.
- `artifactId`: `shipping-quote`, the project/artifact name.
- `version`: `1.0.0`.
- `maven.compiler.release`: `21`, the Java release targeted by compilation.
- JUnit Jupiter: the dependency used for automated tests, with `test` scope.
- Compiler plugin: compiles the source.
- Surefire plugin: runs the tests and writes reports.
- JAR plugin: packages the compiled application and records its entry point.

JUnit is a test dependency, so it is used during testing rather than being required by the application at runtime. The JAR does not bundle a Java runtime; Docker supplies that runtime.

### What does the build command do?

```bash
mvn --batch-mode --no-transfer-progress clean verify
```

`--batch-mode` makes the output suitable for automation. `--no-transfer-progress` hides repetitive download progress.

`clean` removes the old generated build output. `verify` executes the default lifecycle through verification, including the earlier compilation, test, and package phases. It creates `target/shipping-quote-1.0.0.jar` when successful. No extra custom verification plugin is configured here.

```text
Java source (.java)
        -> Java compiler
Compiled bytecode (.class)
        -> tests and packaging
Java archive (.jar)
        -> Java runtime
Running application
```

A **dependency** is a library the project relies on. A **plugin** performs build work. JUnit is a dependency; the compiler and Surefire plugins execute build tasks. Maven downloads these and their own dependencies, which explains the many download messages we saw in the terminal.

## 7. What we tested

The five calculation tests cover amounts below, at, and above the free-shipping threshold, zero, and rejection of a negative amount.

The six HTTP tests cover serving the webpage, the health endpoint, quote responses, invalid input, unknown paths, and rejection of POST requests.

CI also runs the packaged JAR directly with example inputs. This checks that the JAR's entry point works, not just the classes used by the tests. It then briefly starts the web server on the GitHub runner and checks its routes.

These are functional and smoke checks. They are not SAST or DAST security scans, and they are not load tests. `/health` is a simple application response check; there is no database or downstream service to check in this application.

## 8. Reading the pipeline YAML

YAML is a text format for expressing configuration. Indentation creates structure. `key: value` sets a value, and a line beginning with `-` is an item in a list. Keep indentation consistent with spaces.

Our file has two jobs: `build` and `deploy`. Jobs can run on different machines. Steps within a job run in sequence on that job's runner.

### Workflow name and triggers

```yaml
name: Java Maven CI/CD

on:
  push:
    branches: [main]
    paths:
      - 'CI-CD/java-maven/**'
      - '.github/workflows/java-maven.yml'
  pull_request:
    paths:
      - 'CI-CD/java-maven/**'
      - '.github/workflows/java-maven.yml'
  workflow_dispatch:
```

`name` is the display name in the Actions tab. `on` defines when it runs.

- A push must target `main` and change a listed path to trigger this push workflow. `**` matches files below the project directory.
- Pull requests changing the listed paths trigger validation. No target-branch filter is specified for pull requests.
- `workflow_dispatch` enables the Run workflow button. The deployment condition still requires the selected ref to be `main`.

Path filters keep unrelated DevOps notes from rebuilding the Java application.

### Permissions

```yaml
permissions:
  contents: read
```

This limits the workflow's built-in GitHub token to read access to repository contents. The pipeline does not need to push source changes. Artifact actions use their workflow artifact access; we did not add a personal access token for this pipeline.

### Build job and working directory

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    defaults:
      run:
        working-directory: CI-CD/java-maven
```

`ubuntu-latest` selects a GitHub-hosted Ubuntu runner. The job has a ten-minute limit. The working directory tells shell commands where to find `pom.xml`.

This default applies to `run` steps. It does not automatically change the root used by an action's artifact `path` input, which is why artifact paths include `CI-CD/java-maven/`.

### Checkout and Java setup

```yaml
- name: Check out code
  uses: actions/checkout@v7

- name: Set up Java 21
  uses: actions/setup-java@v6
  with:
    distribution: temurin
    java-version: '21'
    cache: maven
    cache-dependency-path: CI-CD/java-maven/pom.xml
```

`uses` runs an existing action. `with` passes settings to it. Checkout puts the repository code onto the runner. Setup Java selects Temurin Java 21 and makes it available to commands. Maven is available on the selected GitHub-hosted runner.

The Maven cache can reuse downloaded dependencies between runs, based in part on `pom.xml`. A cache speeds up builds; it is not the artifact being deployed. The pipeline still compiles and tests the current source.

### Commands and checks

```yaml
- name: Compile, test, and package
  run: mvn --batch-mode --no-transfer-progress clean verify
```

`run` executes a command. A non-zero exit code fails the step. With the normal success conditions, later steps and the dependent deployment job do not proceed after a failed build.

The packaged-app step uses Bash. `run: |` introduces a multiline command block. `set -euo pipefail` makes command failures, unset variables, and failed pipeline components visible as errors. `grep` checks expected output. The negative-input check deliberately expects the Java command to fail.

The website check starts Java in the background, saves the process ID, and registers a `trap` to stop it when the step exits. `curl --fail` rejects HTTP error responses. Retries allow the server time to start. Downloading a page before searching it keeps the HTTP download separate from the content assertion.

The website started on this temporary runner is only a CI smoke test. It is not the persistent local deployment.

### Uploading the output

The report step uses `if: always()` so it attempts to upload reports even if an earlier check fails. If Maven never generated reports, `if-no-files-found: warn` produces a warning.

The JAR step uploads `target/shipping-quote-1.0.0.jar` as the artifact named `shipping-quote`. Missing JAR output is an error. Reports and JARs have seven-day retention configured; they are not permanent releases.

An **artifact** is saved output from a run. Here it is the handoff between the Ubuntu build machine and the Windows deployment machine.

### Deployment job and its gate

```yaml
deploy:
  name: Deploy locally
  needs: build
  if: >-
    github.repository == 'Aasritha-Musunuri/Devops' &&
    github.ref == 'refs/heads/main' &&
    (github.event_name == 'push' || github.event_name == 'workflow_dispatch')
  runs-on: [self-hosted, Windows, X64]
```

`needs: build` connects the jobs and normally requires build success. The `if` expression additionally checks the repository, branch, and event. `>-` folds the multiline YAML text into an expression. Pull-request events do not satisfy this deployment condition.

The labels in `runs-on` select an online self-hosted Windows x64 runner registered to the repository. We registered one on the laptop. The displayed runner name was `SIVADANAM`; the workflow selects matching labels, not that name.

This condition limits our current deployment job. It does not make a general-purpose runner safe for arbitrary untrusted workflows. We must not direct untrusted pull-request code to the laptop or expose its runner credentials.

### Serializing deployments and choosing PowerShell

```yaml
timeout-minutes: 15
concurrency:
  group: shipping-quote-local
  cancel-in-progress: false
defaults:
  run:
    shell: powershell -NoProfile -ExecutionPolicy RemoteSigned -File "{0}"
```

The deployment has a fifteen-minute job limit. The concurrency group prevents two deployments in this group from replacing the container simultaneously. `cancel-in-progress: false` avoids cancelling a running deployment halfway through replacement. This is not a guarantee that every intermediate push will be deployed; newer pending runs can supersede older pending runs.

Windows PowerShell runs the deployment script. `-NoProfile` avoids depending on personal terminal configuration. `RemoteSigned` applies to that launched process, not a persistent machine-wide policy change. Higher-priority organization policies can still apply.

GitHub substitutes a temporary script path for `{0}`. We quote it because the workspace path contains spaces: `My Devops Projects`.

### Download and invoke deployment

```yaml
- name: Download tested JAR
  uses: actions/download-artifact@v8
  with:
    name: shipping-quote
    path: .deployment

- name: Deploy to Docker Desktop
  env:
    DEPLOY_COMMIT: ${{ github.sha }}
  run: ./CI-CD/java-maven/deploy.ps1 -ArtifactDirectory .deployment -ImageTag $env:DEPLOY_COMMIT
```

The deployment job also checks out the deployment files, with `persist-credentials: false` to avoid leaving checkout credentials configured afterward.

Download artifact retrieves `shipping-quote` from this same workflow run. It does not fetch an arbitrary latest JAR from another run. `.deployment` is the destination directory on the laptop's runner checkout.

`${{ github.sha }}` is a GitHub Actions expression containing the commit SHA. `env` exposes it as an environment variable. PowerShell reads that variable as `$env:DEPLOY_COMMIT`. The script uses it as the Docker image tag and revision label, connecting the running application back to source history.

## 9. Why there are two Dockerfiles

**Dockerfile** is for building locally from source. A Maven/JDK build stage runs the tests and creates a JAR. A final JRE stage copies the JAR and runs it. This is a multi-stage build.

**Dockerfile.deploy** is used by CD. CI has already created and tested the JAR, so this file packages that exact downloaded JAR instead of recompiling it:

```dockerfile
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY shipping-quote-1.0.0.jar app.jar
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

- `FROM`: selects a Java 21 runtime base image.
- `WORKDIR`: sets the working directory inside the image.
- `COPY`: adds the tested JAR from the artifact directory, which is the Docker build context.
- `USER`: runs the application with a non-root numeric user and group.
- `EXPOSE`: documents the container port. It does not publish that port by itself.
- `ENTRYPOINT`: starts Java in server mode because no amount argument is supplied.

An **image** is the packaged filesystem and runtime configuration. A **container** is a running instance of an image. We build the runtime image on the laptop; we did not push it to Docker Hub, GHCR, or Azure Container Registry.

The tested JAR is reused, but the final image is built during deployment. The runtime base image uses a tag, not a pinned digest. This is artifact promotion, not a fully immutable prebuilt-image promotion strategy.

## 10. What deploy.ps1 does, in order

1. Accepts the artifact directory and image tag as parameters.
2. Locates Docker and verifies that the JAR exists.
3. Checks that Docker's engine is in Linux container mode.
4. Builds `shipping-quote:<commit-SHA>` using `Dockerfile.deploy` and adds a revision label. A build failure happens before the old application is touched.
5. Looks for the existing container named `shipping-quote`.
6. If present, renames it to a backup name and stops it.
7. Starts the replacement container, using the newly built image.
8. Retries `/health` for up to 30 attempts. Each attempt has a request timeout and there are one-second pauses, so this is not an exact 30-second deadline.
9. Checks that Rs 499 returns Rs 50 shipping and Rs 549 total, and that the webpage contains the form.
10. Removes the old backup container after success.

If a replacement or verification step fails, the script attempts to remove the failed new container, rename the backup to `shipping-quote`, and start it again. This is a basic rollback path. We verified the successful deployment path; we did not deliberately break the application to prove every rollback scenario.

The container run options are important:

```powershell
docker run -d --name shipping-quote --restart unless-stopped -p 127.0.0.1:8082:8080 shipping-quote:<commit-SHA>
```

`-d` starts the container in the background. `--name` gives it a stable name. `--restart unless-stopped` asks Docker to restart it after suitable engine/container restarts, except when deliberately stopped; it does not keep a powered-off laptop serving requests.

`127.0.0.1:8082:8080` binds host port 8082 on loopback to container port 8080. The browser uses host port 8082; Java listens on container port 8080.

There is a brief outage while the old container stops and the new one starts. This is not zero-downtime, blue-green, or Kubernetes rolling deployment. Old image tags are not automatically cleaned up by the script.

## 11. How we built and verified the project

We started with the terminal calculator, tested it through Maven in a Docker container, and added a GitHub Actions CI workflow. The first version had five calculation tests.

We then added the webpage, Java HTTP endpoints, and six HTTP tests. We built and manually started that web version in Docker on the laptop. At that point `localhost:8082` was a manual deployment, not the result of a self-hosted runner job.

Next, we pushed the web version and verified its CI run. We installed the Windows GitHub Actions runner, registered it to the repository using a temporary token, chose not to install it as a Windows service, and started it with `run.cmd`. It reported `Listening for Jobs`.

We added the deployment job and fixed three issues revealed by the real pipeline:

- **Intermittent website-check failure:** piping the HTML download directly into `grep -q` let grep exit after a match and close the pipe before curl finished. With `pipefail`, curl's write error failed the step even though the page responded. We changed it to download into a file and then inspect the file.
- **PowerShell script execution blocked:** Windows' default policy blocked the job script. We selected `RemoteSigned` for the deployment PowerShell process rather than changing the machine-wide setting.
- **Spaces in the runner folder path:** the custom shell treated an unquoted temporary path as separate arguments. Quoting `"{0}"` fixed the path handling.

Finally, both jobs passed. We inspected Docker and confirmed that the running container's image tag matched the commit deployed by that run, and checked the health and quote endpoints.

The last deployment verified during this work was on **30 October 2026**:

- [Successful CI/CD run](https://github.com/Aasritha-Musunuri/Devops/actions/runs/40991415313)
- Commit: `a98ddc052be3944fa7a2fdc85e2acadb9c618d3b`
- Container image: `shipping-quote:a98ddc052be3944fa7a2fdc85e2acadb9c618d3b`
- Build: all 11 tests passed.
- Deployment: completed on the laptop runner, with application checks passing.

That run confirms the setup worked on 30 October. Before another demo, start Docker and check that the runner is online. The JAR and reports from the old run may have expired because we kept artifacts for seven days.

## 12. How to demonstrate it again

First open Docker Desktop in Linux container mode. Open another PowerShell terminal for the runner:

```powershell
cd "C:\Users\yaswa\Desktop\My Devops Projects\actions-runner"
.\run.cmd
```

Keep it open. If it is already listening in another terminal, use that existing process rather than starting a second copy. The registration must still be valid, and the runner must be compatible with the actions in the workflow.

Open the repository's Actions tab, choose **Java Maven CI/CD**, and run the workflow on `main`. You can also commit a small relevant application change and push it to `main`. Observe that build finishes before deployment begins.

Once deployment passes, open `http://localhost:8082` on the laptop. Try Rs 499 and Rs 500. Then run:

```powershell
docker ps --filter name=shipping-quote
docker inspect shipping-quote --format '{{.Config.Image}}'
docker logs shipping-quote
Invoke-RestMethod 'http://localhost:8082/health'
Invoke-RestMethod 'http://localhost:8082/api/shipping?amount=499'
```

Compare the image tag to the new run's commit SHA. That is evidence that the pipeline's version is running, rather than an older container that happened to be available.

Make source changes in `CI-CD/java-maven`, commit them, and push them to GitHub. Leave the runner's generated checkout alone; it fetches its own copy of the repository for each job.

If deployment is queued, check whether the runner is online and has the requested labels. If the build fails, open the first failing CI step. If deployment fails, inspect its job log and Docker logs. If the site is unavailable, check Docker, the container state, and the published port before changing the application.

Stopping `run.cmd` stops the runner from accepting more jobs. It does not stop an existing application container. Stopping Docker or powering off the laptop makes the local application unavailable.

## 13. What to explain in the interview

A short description of the implemented project:

> I set up a GitHub Actions CI/CD pipeline for a Java shipping-calculator application. Maven compiles the code, runs 11 automated tests, and packages a runnable JAR on a GitHub-hosted Ubuntu runner. After CI passes on main, a Windows self-hosted runner on my laptop downloads that same JAR and packages it into a Java runtime Docker image. A PowerShell script replaces the application container and checks the health endpoint, webpage, and calculation. I used my laptop as the deployment host because I had no remote Azure environment configured. It is a local practice deployment, and I verified the running image against the workflow's commit SHA.

For a demo, show the two jobs in Actions, the deployed webpage, and the image tag matching the run's commit. Be ready to explain why CI and deployment run on different machines.

### Why not run the website permanently on the GitHub-hosted runner?

That runner is temporary and cleaned up after the job. We start the website there briefly for testing, then deploy to a host that can keep the application running.

### Why did CD not rebuild the Java source?

We wanted to deploy the JAR that passed CI. The artifact transfers that exact JAR between machines. CD builds only the runtime container image around it.

### Does self-hosted mean a different CI/CD tool?

No. GitHub Actions coordinates both jobs. Self-hosted describes who supplies and maintains the runner machine.

### Why was Docker needed?

It packages the runtime with the application and provides a consistent way to start it. The runner executes the automation; Docker runs the deployed application. They are different components.

### Is this an Azure or Kubernetes deployment?

No. The target is Docker Desktop on a laptop. We used neither Azure infrastructure nor Kubernetes for this task. We also did not use Jenkins, Argo CD, Helm, Terraform, or Ansible here. Those belong to other planned exercises.

### What would change for a remote server?

The destination would be a remote host instead of the laptop. We would need an agreed hosting environment, access credentials or identity, network access, and usually a registry for the built image. A deployment job could use an appropriate runner or remote connection. Public access would also need suitable domain, TLS, and routing configuration. These are future changes, not features already implemented.

### What are the current limitations?

It is a single-host practice deployment with brief replacement downtime, basic rollback logic, and no intentional rollback failure test. It has no public endpoint, HTTPS setup, database, registry publishing, SAST/DAST stage, or production monitoring. The laptop and Docker must be available, and its runner must be online for new deployments. The final image is built on the deployment host rather than promoted as a prebuilt immutable image.

### What would you improve next?

Add security scanning, build and scan the container image in CI, publish it to a registry and deploy by digest, test rollback deliberately, and move to an isolated deployment host. A production setup would need its own availability, access-control, monitoring, and release requirements.

## 14. The sequence to remember

**Source code -> checkout -> Java setup -> Maven build and tests -> JAR artifact -> local runner -> runtime Docker image -> container replacement -> application checks.**

GitHub stores the source and coordinates the workflow. Maven builds Java. JUnit checks behavior. The artifact connects CI to CD. The self-hosted runner executes local deployment. Docker hosts the application. The browser uses the deployed website.
