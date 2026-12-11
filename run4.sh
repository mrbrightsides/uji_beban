cd /tmp/lt
start(){ ~/.foundry/bin/anvil --block-time 12 --accounts 1000 --balance 1000 --gas-limit 30000000 --hardfork shanghai --silent > anvil4.log 2>&1 & A=$!; for i in $(seq 1 120); do curl -s -X POST -H 'content-type: application/json' --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId"}' 127.0.0.1:8545 >/dev/null && break; sleep 1; done; }
start
JOBS='[["escrow",2],["escrow",5],["escrow",10],["escrow",20],["escrow",40]]' OUT=/tmp/lt/res_orig_escrow.json node load4.mjs > load4.log 2>&1
kill $A; sleep 2; start
WS=1 JOBS='[["traceability",40]]' OUT=/tmp/lt/res_orig_tr40.json node load4.mjs > load5.log 2>&1
echo DONE >> load5.log
kill $A
