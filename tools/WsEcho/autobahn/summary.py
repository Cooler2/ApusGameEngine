# Summary of an Autobahn report: counts by behavior and every case that is not OK.
# Usage: python tools/WsEcho/autobahn/summary.py [reports/server]
import json,os,sys
from collections import Counter
base=sys.argv[1] if len(sys.argv)>1 else os.path.join(os.path.dirname(__file__),'reports','server')
data=json.load(open(os.path.join(base,'index.json')))
def key(case):
    return [int(x) for x in case.split('.')]
for agent,cases in data.items():
    beh=Counter(c['behavior'] for c in cases.values())
    close=Counter(c['behaviorClose'] for c in cases.values())
    print(agent,len(cases),'cases; behavior:',dict(beh),'close:',dict(close))
    for case in sorted(cases,key=key):
        c=cases[case]
        if c['behavior'] in ('OK','INFORMATIONAL') and c['behaviorClose'] in ('OK','INFORMATIONAL'):
            continue
        print('  %-8s %-14s close=%-14s %5d ms  %s'%(case,c['behavior'],c['behaviorClose'],c['duration'],c['reportfile']))
