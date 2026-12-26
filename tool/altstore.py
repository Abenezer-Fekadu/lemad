"""Writes the source of AltStore and SideStore from the releases on GitHub that have an IPA."""
import json
import subprocess
import sys

repo = sys.argv[1]
owner, name = repo.split('/')
site = f'https://{owner.lower()}.github.io/{name}'
releases = json.loads(subprocess.run(['gh', 'api', f'repos/{repo}/releases?per_page=20'], capture_output=True, check=True, text=True).stdout)
versions = []
for r in releases:
    for a in r['assets']:
        if a['name'].endswith('.ipa') and not r['draft']:
            versions.append({
                'version': r['tag_name'].lstrip('v'),
                'date': r['published_at'],
                'localizedDescription': r['body'] or '',
                'downloadURL': a['browser_download_url'],
                'size': a['size'],
                'minOSVersion': '15.0',
            })
print(json.dumps({
    'name': 'Lemad',
    'identifier': 'app.lemad.source',
    'sourceURL': f'{site}/altstore.json',
    'apps': [] if not versions else [{
        'name': 'Lemad',
        'bundleIdentifier': 'app.lemad',
        'developerName': owner,
        'subtitle': 'See where your money goes',
        'localizedDescription': 'Reads the messages of your bank and shows your balances, what comes in, what goes out, and every fee. Everything stays on your iPhone.',
        'iconURL': f'{site}/icons/Icon-512.png',
        'tintColor': '0E5A43',
        'versions': versions,
        'appPermissions': {'entitlements': [], 'privacy': {'NSFaceIDUsageDescription': 'Opens Lemad with your face.'}},
    }],
    'news': [],
}, indent=2))
