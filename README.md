# Paket Uji Kontrak Asli STC Ultimate

Isi folder ini:

- Kode kontrak asli (.sol).
- `foundry.toml`: Solidity 0.8.24, EVM shanghai, optimizer 200.
- `Orig.t.sol`: 8 uji fungsional keamanan. Jalankan dengan `forge test -vv` setelah menaruh `.sol` di `src/` dan file uji di `test/`.
- `gasorig.mjs`: gas receipt n=30.
- `load3.mjs` / `load4.mjs` + `run3.sh` / `run4.sh`: uji beban Anvil dengan waktu blok 12 detik dan batas gas 30 juta.
- Hasil: `gas_kontrak_asli.json` dan `loadtest_results_kontrak_asli.json`.

## Iterasi V2

- V2.t.sol: 17 skenario Foundry untuk kontrak V2 revisi (sengketa per milestone, jendela 14 hari). Semua lulus.
- gasv2.mjs dan gas_kontrak_v2.json: pengukuran gas V2 di Anvil. Hasilnya cocok dengan STC Lab (selisih ≤12 unit), misalnya completeActivity 70.744 dan triggerEvent 87.500.
- Jalankan: forge test --match-contract V2Test -vv
