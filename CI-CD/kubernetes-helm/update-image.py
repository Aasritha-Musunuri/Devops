"""Record a published image tag in the deployment configuration on main."""

import base64
import json
import os
import re
import urllib.request


def main():
    tag = os.environ['IMAGE_TAG']
    if not re.fullmatch(r'[0-9a-f]{40}', tag):
        raise ValueError('Expected a full Git commit SHA as the image tag.')
    repository = os.environ['GH_REPOSITORY']
    path = 'CI-CD/kubernetes-helm/chart/values-gitops.yaml'
    url = f'https://api.github.com/repos/{repository}/contents/{path}'
    headers = {
        'Authorization': f"Bearer {os.environ['GH_TOKEN']}",
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
    }
    request = urllib.request.Request(url + '?ref=main', headers=headers)
    with urllib.request.urlopen(request) as response:
        current = json.load(response)
    content = base64.b64decode(current['content']).decode('utf-8')
    updated, count = re.subn(r'^  tag: .+$', f'  tag: {tag}', content, flags=re.MULTILINE)
    if count != 1:
        raise ValueError('Expected exactly one image tag in deployment values.')
    if updated == content:
        print('Deployment already references this image.')
        return
    payload = {
        'message': f'Deploy shipping image {tag[:7]}',
        'content': base64.b64encode(updated.encode('utf-8')).decode('ascii'),
        'sha': current['sha'],
        'branch': 'main',
    }
    request = urllib.request.Request(
        url, data=json.dumps(payload).encode('utf-8'), headers=headers, method='PUT'
    )
    with urllib.request.urlopen(request) as response:
        result = json.load(response)
    print(f"Updated deployment configuration: {result['commit']['sha']}")


if __name__ == '__main__':
    main()
