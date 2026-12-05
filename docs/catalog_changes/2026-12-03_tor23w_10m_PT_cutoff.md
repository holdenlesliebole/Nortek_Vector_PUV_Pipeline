# TOR23W MOP586_10m pressure and thermistor cutoffs at 2023-12-25 10:00 UTC

```catalog-change
status: pending (built and verified locally 2026-12-03; not pushed; nothing committed)
files:
  - L1/TOR23W/MOP586_10m_processed.mat
  - L2/TOR23W/MOP586_10m_L2.mat
  - L3/TOR23W/MOP586_10m_L3.mat
  - L4/TOR23W/MOP586_10m_L4.mat
  - L4_xspec/TOR23W/xspec.mat
code_ack:
  - L1: built from uncommitted edits to L1_raw_to_qc/PUV_raw_process.m, puv_channel_qc.m and new l1_channel_cutoffs.m (the change this entry publishes), plus the empty-beamStep guard; needs HLB acknowledgement and a commit before push
  - L2: same build; no L2 code changed
  - L3: same build; shared/prov_applied.m and shared/check_prov.m changed (L1 stamp and check only)
  - L4: same build; no L4 code changed
  - L4_xspec: same build; no xspec code changed
fallback_ack: false
```

Not an HLB decision yet: proposed 2026-12-03 from a Paper_2 exploratory check
(`Paper_2/docs/RESULTS_nearbed_followup_2026-11-22.md`, Test 6 and its follow-up). New config fields
`pInvalidFrom` and `TInvalidFrom`, both 2023-12-25 10:00 UTC. Evidence (config line): in the raw `.sen`
the 09:00 hour reads 17.49 to 17.52 degC and from 10:00 the thermistor swings -7.00 to 40.98 degC; in the
raw `.dat` the 09:00 hour reads 8.76 to 9.97 dBar and the 10:00 hour 0 to 318.6 dBar (79% outside
[pMed/2, 2 pMed]). Both channels failed in the same hour. The cutoff is the start of that hour, so the last
good segment stays whole (the velInvalidFrom rule). The 2026-07-09 failure doc dated the thermistor failure to
26 Dec from daily means; the hourly raw puts it at 10:00 on 25 Dec.

Driver and gates: `scripts/rebuild_tor23w10m_PTcutoff_2026_12_03.m`; log
`outputs/_logs/tor23w10m_PTcutoff_2026-12-03.log`. G1a: L1 rebuilt from raw without the cutoffs reproduced the
stored L1 (11,307,915 samples), after two post hoc corrections for fields absent by construction (recorded in
the header). Break test (cutoffs at 11:00) failed G1b as required and saved nothing.

How big:
- L1: before 10:00 every field identical (7,002,665 samples). From 10:00, P and T NaN and `valid_p`,
  `valid_T` false on all 4,305,250 samples; the old flags had passed 316,436 pressure and 108,468 temperature
  samples. Phase A (25 Dec 10:00 to 30 Dec 03:00): velocity-valid 811,762 to 811,828 of 813,600 samples; U
  changed on 807,113 (median relative 0.0002, max 0.157 m/s on samples that move from live to static tilt).
  Tref 17.0600 degC unchanged; beam-step Delta 1.4285 m/s unchanged (nDeltaEdges 4,639 to 4,642).
- L2: the 972 segments before 10:00 unchanged; `segValid` 972, `segValid_vel` 1,085, `segValid_p` 972, all
  unchanged. On the 113 Phase A velocity-only segments: skewness max |change| 0.008 (25 Dec 10:30), 0.002 or
  less on 28 and 29 Dec; `u_uabs3` max relative 3.5%; uMean, vMean under 0.6 mm/s. `Tmean` now NaN there
  (was 13.5 to 19.1 degC from the dead sensor).
- L3: the 972 valid segments equal; fallback temperature 17.0476 to 17.0607 degC, which moves T_used, nu, ws,
  theta_cr and tau_cr on invalid segments only; uMean, vMean as L2. Storm events unchanged.
- L4: identity-aligned; eta and bispectra unchanged before 10:00; `moments` moves.
- L4_xspec/TOR23W: rebuilt, 15 pairs, no field moved.
- Not rebuilt: Altimeter_Pipeline L4_TP_10m, which merges PUV uMean/vMean (moved under 0.6 mm/s on Phase A);
  its Hs/Ub there are already MOP. Paper 1 and Paper 2 sidecars not regenerated.

Backup: `outputs/_pre_tor23w10m_PTcutoff_backup_2026-12-03/` (1.2 GB: L1, L2, L3, L4, xspec). EXPIRES: delete
once this entry is pushed and verified, and record the deletion here. Raw cache used for the L1 build
(`raw_cache/TOR23W`, 2.1 GB) was deleted 2026-12-03 after the build; regenerate from
`/Volumes/group/PUV_data/Vector/Torrey20231114-20240118/MOP586_10m16306/`.
