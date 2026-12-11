cd /tmp/lt
~/.foundry/bin/anvil --block-time 12 --accounts 1000 --balance 1000 --gas-limit 30000000 --hardfork shanghai --silent > anvil3.log 2>&1 &
A=$!
for i in $(seq 1 120); do curl -s -X POST -H 'content-type: application/json' --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId"}' 127.0.0.1:8545 >/dev/null && break; sleep 1; done
JOBS='[["reservation",2],["reservation",5],["reservation",10],["reservation",20],["reservation",40],["traceability",2],["traceability",5],["traceability",10],["traceability",20],["traceability",40],["escrow",2],["escrow",5],["escrow",10],["escrow",20],["escrow",40]]' OUT=/tmp/lt/res_orig.json node load3.mjs > load3.log 2>&1
echo DONE >> load3.log
kill $A
