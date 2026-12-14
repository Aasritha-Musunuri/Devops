# Terraform and Ansible deployment evidence

## Verified runs

- [Initial automated deployment](https://github.com/Aasritha-Musunuri/Devops/actions/runs/49252850703): both jobs passed for source commit `16cee8489046245d927f7d5b75002cfb61b64950`. The deployment ran on `terraform-ansible-wsl`, and a Docker inspection confirmed that source revision on the running container.
- [Shared application badge update](https://github.com/Aasritha-Musunuri/Devops/actions/runs/49271413751): both jobs passed for source commit `9ec29afae896fe6d657fc919b4083d703ba5a981`.
- Before automation, the application worked through Nginx on port 8086. A repeated manual Ansible run returned `changed=0` and `failed=0`.

## Successful pipeline

Both jobs passed for the shared application badge update: image build and publication on GitHub, followed by Terraform and Ansible deployment on the local Ubuntu runner.

![Terraform and Ansible pipeline with both jobs passed](screenshots/01-pipeline-success.png)

## Deployment verification

The deployment log shows `ok=12`, `changed=2`, `unreachable=0`, and `failed=0`. The final message confirms the commit-tagged image was verified through Nginx on port 8086. The deployment intentionally reloads Nginx, so its change count differs from the repeated manual configuration run.

![Successful Ansible recap and verified deployment message](screenshots/02-deployment-log.png)

## Working website

The browser screenshot shows the application at `localhost:8086`. An order of Rs. 500 receives free shipping, with a total of Rs. 500.

![Shipping calculator served through Nginx on port 8086](screenshots/03-shipping-website.png)
