"""The notes of a release, from what the app itself shows under Updates."""
import json
import sys

for v in json.load(open('app/assets/changes.json')):
    if v['version'] == sys.argv[1]:
        print('\n'.join(f"- {c['title']}: {c['text']}" for c in v['changes']))
        break
else:
    sys.exit(f'app/assets/changes.json says nothing about {sys.argv[1]}')
