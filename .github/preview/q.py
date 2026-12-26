import json,sys
try:
    r=json.load(open(sys.argv[1]))['results']['bindings']
    print(len(r),'films, in store',sum(1 for x in r if x['stores']['value']),[x['name']['value']+' '+x.get('year',{}).get('value','?') for x in r[:14]])
except Exception as e: print('bad',e)
