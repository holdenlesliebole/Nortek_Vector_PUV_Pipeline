# Changelog

Code-level changes, newest first. Commit hashes refer to this repository.
What each change did to the published catalog, with measured sizes, is in
`docs/catalog_changes/`; the server copy has its own `CHANGELOG.md` per
catalog version. Changes before 2026-10-07 are recorded in `PIPELINE_NOTES.md`
and the dated `docs/RESULTS_*.md` logs.

## Unreleased (2026-12-03), record-level pressure and thermistor cutoffs; not committed

- **New `instr.pInvalidFrom` / `instr.TInvalidFrom`** (scalar datetime, TimeZone 'UTC', source on
  the config line). New `L1_raw_to_qc/l1_channel_cutoffs.m` turns them into per-sample masks and
  fails closed on a cutoff with no TimeZone, a non-scalar cutoff, or a misspelled cutoff-like field.
  `puv_channel_qc` takes the masks as an optional 8th argument and applies them to `valid_p` and
  `valid_T` before anything derived from them (tilt trust, Tref, the c(T) fit, the sound-speed
  rescale, `valid_joint`). `PUV_raw_process` stores what was applied at `PUV.qc.channelCutoff`;
  `prov_applied` stamps `pInvalidFrom`/`TInvalidFrom` on L1, and `check_prov` refuses an L1 whose
  stamp disagrees with the config. Why: the per-sample range gates pass the part of a dead
  channel's wander that lands inside them. At TOR23W MOP586_10m they passed 316,436 dead pressure
  and 108,468 dead temperature samples, which reached PUV.P, PUV.T, L2 `Tmean` and L3
  `T_used`/`nu`/`ws`/`theta_cr`, and (through tilt trust) rotated some Phase A velocity with the
  live, jittery tilt instead of the static one. Test: `validation/test_l1_channel_cutoff.m`
  (15/15; its break cases, a cutoff one hour late and today's uncut behavior, fail as required).
- **Applied to TOR23W MOP586_10m:** both cutoffs 2023-12-25 10:00 UTC, the hour the sensor block
  failed in the raw `.sen` and `.dat` (evidence on the config line). Rebuilt L1 from raw, then L2,
  L3, L4 and the TOR23W xspec, by `scripts/rebuild_tor23w10m_PTcutoff_2026_12_03.m` (gates fixed
  before running, two post hoc gate corrections recorded in its header; log
  `outputs/_logs/tor23w10m_PTcutoff_2026-12-03.log`). Change entry:
  `docs/catalog_changes/2026-12-03_tor23w_10m_PT_cutoff.md` (pending, not pushed).
- **Defect fixed in `PUV_raw_process`:** setting `beamStep` on one instrument of a config's struct
  array (TOR23W MOP586_5m, 2026-11-14) gives every other instrument an empty `beamStep`, which
  `merge_struct` could not take, so no other TOR23W instrument could be rebuilt at L1. Now skipped
  when empty.

## Unreleased (2026-11-13), beam-step correction, hand-merged with `swart-amplitude-20261111`
(which contains `tb-period-20261105`) per HLB's decision of 2026-11-13; not committed

No catalog output rebuilt. The next L1 rebuild changes velocity on every XYZ record that
has steps; that rebuild, its change entry and its size declaration are HLB's decision.

- **L1 beam-step correction.** `PUV_raw_process.m` now removes Nortek Vector one-beam
  velocity steps (k·Δ along one or two beams, Δ ≈ 1.5 m/s, |k| ≤ 2) in beam space, on the
  velocity as recorded (after QC and trim, before the sound-speed factor, tilt rotation and
  the XYZ `W = -W` flip). New `L1_raw_to_qc/vector_beam_step_correct.m` (rule) and
  `vector_head_matrix.m` (head transformation matrix from every `.hdr` and the binary's
  Head Configuration record, which must agree); `read_VEC.m` returns `meta.headT`. New L1
  fields: `qc.vel_beamstep_k` (N x 3 int8), `qc.vel_beamstep_unconfirmed`, `qc.beamstep`,
  `head.T`, `head.info`. ENU and decimated records are stamped and left unchanged. Spec,
  tests and results: `docs/SPEC_L1_beam_step_correction_2026-11-13.md`; tests
  `L1_raw_to_qc/test_vector_beam_step.m` (self-contained) and
  `validation/validate_beam_step_20261113.m` (real data, via `cfg.beamStep.dumpInputTo`).

## Unreleased (2026-11-11, bed-stress amplitude and Swart rough-flow friction factor)

- **Defect corrected in `shared/bed_stress_ks.m` and `shared/bed_stress.m`.** The three-branch
  friction factor labeled Swart (1974) used `f_w = 0.0521 r^-0.187` for `r > 70` (more than 99 % of
  TBR23 segments). That is Soulsby's smooth-bed turbulent formula (argument: wave Reynolds number)
  applied to relative roughness, 20 % to 40 % above the rough-bed forms at the observed r. The RMS
  near-bed speed was also used as if it were the amplitude. Now `u_br = sqrt(2) Ub`,
  `A = u_br T / (2 pi)`, `f_w = min(0.3, 0.00251 exp(5.21 r^-0.19))` (Swart 1974 in the form of Soulsby
  and Whitehouse 1997, Eq. 13), `tau_b = 0.5 rho f_w u_br^2`. Both routines still take the RMS speed
  `Ub` as first argument and convert inside; `Aw` is now the amplitude excursion. Roughness rules
  unchanged (`2.5 D84` and legacy `10 D50`).
- `PUV_L2_spectral` stores `L2.ubr = sqrt(2) L2.Ub` (m/s). `bed_stress` added to the L2 key-function
  list in `build_provenance.m`, so a change to either routine changes the L2 code stamp.
- `tests/test_bed_stress_swart.m`: hand-derived f_w at r = 1, 10, 100, 300, 1000 and one worked
  case; registered in `validation/run_all_tests.m`.
- Rebuilt for TBR23 only (L2 and L3). All other deployments' L2 and L3 still carry the old stress
  (and, apart from TBR23, the T_p period) and are NOT rebuilt; their products and anything that
  reads them (Paper 2, Altimeter L4, validation) are stale with respect to this change.

## Unreleased (2026-11-05, bed-stress period)

- **tau_b uses the spectral near-bed period T_b.** `PUV_L2_spectral` stores `L2.Tb`
  (`shared/near_bed_period.m`: T_b = 2 pi A_b / u_b from S_ubed = (Suu+Svv)/cosh(k z_s)^2 over
  0.04 Hz to min(0.25 Hz, fCut)) and forms A_w = U_b T_b / (2 pi) for `tau_b`, `fric_w`, `Aw`.
  `opts.bedstressPeriod` is `'Tb'` (default) or `'Tp'` (earlier behavior); `L2.Tp` is unchanged.
  `scripts/apply_per_site_ks_to_L2.m` takes `'period'` the same way. TBR23 L2 and L3 rebuilt:
  every other L2 field is bit-identical to the pre-switch build; mean tau_b rises ~1-3 %.
  Not yet applied to other deployments; their L2 files still carry the T_p stress.

## Unreleased (2026-10-16, Solana)

Change entry: `docs/catalog_changes/2026-10-16_solana_sol25a_heading_sol26a.md`.

- **Time-varying XYZ heading.** `instr.headingSmoothHours` (compass mode only,
  `heading = NaN`) rotates each sample by the compass heading smoothed with a
  circular moving mean over that many hours (`L1_raw_to_qc/xyz_heading_series.m`),
  for a mount that turned during the deployment. The XYZ rotation moved into
  `L1_raw_to_qc/xyz_to_buoy_frame.m` (same arithmetic, scalar or per-sample
  heading). `PUV.rotation.sensor` stays the record median; the series is stored
  at 1-minute steps in `PUV.rotation.sensorSeries`/`sensorTime`. Test:
  `validation/test_xyz_heading_rotation.m`.
- **SOL25A** uses it (`headingSmoothHours = 1`): its mount turned from about
  17.4 to 13.9 deg magnetic on 2025-04-02, 11:30-16:00 UTC.
- **SOL26A** added: Solana MOP 654.5, 7 m, S/N 15277, 2026-02-25 to 2026-05-07.
- `validation/compare_derived_quantities.m` also returns the matched hours
  (`seg_time`, `seg_idx`) and the MOP shore-normal.

## Unreleased (2026-10-16)

Change entry: `docs/catalog_changes/2026-10-16_catalina_avalon_tide.md`.

- **Catalina tide station.** CAT21A and CAT21B set `cfg.tideStation =
  '9410079'` (Avalon, 1.92 km from the instrument) instead of 9410230 (La
  Jolla, 110 km). Their L3 was rebuilt; only `tidal.depth_pred` (2.5 cm rms
  change over CAT21A), the station fields and provenance differ.

## Unreleased (2026-10-15)

No catalog output value changes. Change entry:
`docs/catalog_changes/2026-10-15_driver_provenance_tides.md` (acknowledges the
code change for L1-L4 and L4_xspec at the next push).

- **Provenance from the drivers.** `PUV_L{1..4}_driver`, `PUV_L{1..4}_run_all`,
  `PUV_L4_xspec_driver` and `PUV_L4_xspec_run_all` save through the new
  `shared/save_with_provenance.m`: the same embedded `prov` block and
  `.prov.json` sidecar as the catalog rebuild, parents linked by `build_id`.
  Test: `validation/test_driver_provenance.m` (data test, needs
  `raw_cache/COR16B` and NOAA): 18/18 files pass `check_prov` (0/18 on the
  previous drivers, all "HARD: no provenance").
- **No-git checkouts.** `build_provenance` records
  `git_hash = 'unknown (no git)'` (and `dirty = true`) for a checkout without
  `.git` instead of erroring, and `check_prov` SOFT-refuses such a file until a
  change entry acknowledges the level (the previous `check_prov` HARD-refused
  it as an unknown commit). `test_provenance` cases 11a-c.
- **Known field failures.** `instruments(k).knownFailed = '<cause>; <source>'`
  marks the 7 configured instruments with no L1 (SIO24B, SIO24C, SIO25A,
  SOL23/MOP651_5m, TOR24S/MOP586_15m, TOR24W/MOP586_5m, TOR25S/MOP586_5m;
  causes from `docs/deployment_database_overview.md`). The drivers skip them
  with a `KNOWN FAILED` line and end in error only on new failures; the
  `run_all` errors now name the failed labels. `audit_registry_loads` lists
  configured instruments without an L1 as KNOWN FAILED or MISSING. Test:
  `validation/test_known_failed.m` (18/18; 0/18 on the previous drivers).
- **Tide station per deployment.** `cfg.tideStation` (NOAA CO-OPS id) is set
  in every config; all San Diego configs use 9410230 (La Jolla), as built.
  `PUV_L3_currents(L3, L2, opts)` fetches it through the new
  `shared/noaa_tide_predictions.m` (the toolbox `getztide2` request with the
  station as an argument; identical output for 9410230 on two 30-day windows,
  721/721 values), so `getztide2` leaves `external_deps` (12 -> 11 L3 files).
  With no station, La Jolla is the default only inside San Diego County;
  elsewhere L3 errors. The station is stored in `L3.tidal.station` and stamped
  in L3 provenance, and `check_prov` refuses an L3 whose stamped station
  differs from the config. Catalina (CAT21A/B) keeps 9410230, flagged in its
  config as a known approximation pending a decision (nearest harmonic station
  9410079 Avalon, 1.9 km; 2.8-3.0 cm rms difference over the deployments).
- **L3 refuses silent tidal fallbacks.** `PUV_L3_currents` errors when the
  NOAA download fails (was: silent t_tide depth fallback; only the rebuild
  script refused it) unless `opts.allowTtideFallback = true`, and when t_tide
  is missing (was: warning and an L3 without tidal/subtidal) unless
  `opts.allowNoTides = true`. Test: `validation/test_l3_tide_station.m` (9/9;
  0/9 on the previous `PUV_L3_currents`).

## Unreleased (2026-10-14, repository polish)

- L3 drivers (`PUV_L3_driver`, `PUV_L3_run_all`) pass the config's
  `l1_qc_opts(cfg).Tvalid` to `PUV_L3_transport`. They used the [-2 40]
  default, so a thermistor reading inside that range but outside the site range
  set the segment's viscosity. The catalog was not affected: it was built by
  `rerun_heading_ws_2026_10_07.m`, which already passed the config value. Test:
  `validation/test_L3_driver_tvalid.m` (6/6; 0/6 on the previous drivers).
- All `PUV_L{1..4}_driver`, `PUV_L{1..4}_run_all` and `PUV_L4_xspec_run_all`
  end with an error naming every config that threw and every record not
  written, instead of printing "Done.". Test:
  `validation/test_driver_loud_failures.m` (9/9; 0/9 on the previous
  drivers).
- `PUV_L1_driver` and `PUV_L2_driver`: the catch block formatted the stack
  with `arrayfun(@(s) string(s.name), ...)`, which throws
  `MATLAB:invalidConversion`, so the first failed instrument aborted the
  deployment with that error in place of the real one. Found by the test above.
- `run_L4_refresh_watchdog.sh` rebuilds `L4_xspec`, with provenance, once
  after its last MATLAB launch, for every deployment with an xspec and at least
  one record that passed in any launch (new stage `xspecprov` in
  `rerun_heading_ws_2026_10_07.m`; combined launches run with
  `skipXspec = true`). Before, xspec ran at the end of each launch, so a
  launch killed for a hang skipped it. On a hang the watchdog now kills its own
  launch's process tree, not the first MATLAB matching a pattern. Test:
  `validation/test_watchdog_xspec.sh` (4/4; 3/4 on the previous watchdog,
  which never rebuilt the xspec of a deployment whose record passed in a
  launch later killed for a hang). Stage `xspecprov` was also run for SOL23
  into a scratch tree: the result equals the catalog xspec in every field but
  `builtAt`, and its sidecar links both parent L4 build_ids.
- `validation/run_all_tests.m`: one entry point for the self-contained tests.
- 14 unreferenced one-off scripts moved to `scripts/archive/` (README there).
- `L2_spectral/test_pressure_correction_synthetic.m` adds its own repository's
  `shared/` instead of an absolute path on the maintainer's machine.
- Docs: README, `docs/pipeline_levels.md`, `PIPELINE_NOTES.md`,
  `docs/NEW_DEPLOYMENT.md` updated for the changes below.

## 2026-10-14

- `shared/ws_to_D.m`: grain diameter from settling velocity, the inverse of
  `settling_velocity`, with `validation/test_ws_to_D_20261014.m` (4efe10b).
- `copy_to_server`: a baseline push now writes the change entries into the
  server `CHANGELOG.md` (it dropped them when no file counted as changed)
  (8552249).
- Change entries: the t_tide path move needs no rebuild (22a89fe); all 65
  records got L2-L4 in the combined rebuild (82a094d).

## 2026-10-13

- `l1_qc_opts`: `offBedDbar` is absent from the defaults (absent = off), so
  existing L1 `qc.opts` still equal their config (a4ee50d; supersedes the
  explicit `Inf` of 1d3acf2).
- Combined rebuild: when L2 is rebuilt, storm events are reported, not gated;
  the CDIP storm-reference data stays a hard gate. The L4 Z gate fails only on
  a new flag, so an already-flagged record (RUBY22/MOP582_30m) can be rebuilt
  (761eb86).
- Catalog change entry for the combined rebuild (9175471).

## 2026-10-12

- t_tide fallback path and docs point at `Research/toolbox/t_tide_v1.3`
  (4be9065, merged 6e70e8b). Same bytes as before (12/12 external-dependency
  SHA-256 match the L3 stamps).

## 2026-10-09

- **Provenance** (0c1ecc0, f2167bd, 5afd08c). `shared/build_provenance`,
  `write_prov_sidecar`, `read_prov`, `check_prov`, `prov_applied`: every output
  gets an embedded `prov` block and a `<file>.prov.json` sidecar with build_id,
  git hash, resolved key functions, parents' build_ids, applied choices,
  fallbacks and the SHA-256 of the saved bytes. `shared/external_deps` lists
  the 12 out-of-repo files L3 needs and the stamps record their hashes.
  `scripts/backfill_provenance.m` writes marked sidecars for files built
  before stamping. `copy_to_server` refuses files by `check_prov` (HARD and
  SOFT refusals) and requires a change entry in `docs/catalog_changes/` for
  any file whose bytes changed. Tests: `validation/test_provenance.m` (14/14).
- **Gap fills** no longer extrapolate past segment edges: all 18 `fillmissing`
  calls in L2-L4 use `'EndValues','nearest'`; `PUV_L3_currents` fits t_tide only
  over the span where velocity exists (d95012c). Test:
  `validation/test_fillmissing_endvalues.m` (40806d0).
- **L3 sediment physics** (247e3d0). `settling_velocity` gains shape options;
  default `natural_nominal` (Ferguson & Church 2004, C1 20, C2 1.1), and it
  returns the constants used. `seawater_nu` and `soulsby_whitehouse_theta_cr`
  move into `shared/` (the latter had been reached through Paper_1 on the
  path). `PUV_L3_transport(L3, L2, opts)`: per-segment viscosity from
  `L2.Tmean`, per-segment ws, theta_cr and tau_cr, per-fraction Rouse
  (`rouse_D16/_D50/_D84`). Test: `validation/test_L3_transport_closure.m`.
- **Deterministic t_tide**: each call runs under `rng(0,'twister')` and
  restores the caller's state (3ccbcd9). Test:
  `validation/test_l3_currents_determinism.m` (reads outputs).
- **NOAA tidal depth required** in the combined rebuild; `L3.tidal.depth_source`
  and `ttide_rng` are stamped (1ae303d). The combined stage rebuilds L3 in full
  for every record (441bbaf).
- **Off-bed pressure QC**: `puv_channel_qc` can fail `valid_p` during vertical
  transit (a61cdaa); left off until the next L1 rebuild (1d3acf2, a4ee50d).
  Scenario E in `L1_raw_to_qc/test_puv_channel_qc.m`.
- Disputed headings: LPL23 has no usable log value and TOR25S/MOP586_10m is not
  disputed; 12 of 45 listed (e41154a).
- `copy_to_server` change-entry checks (B2/B4), combined record lists,
  generalized watchdog (378959e).

## 2026-10-08

- `audit_L4_coverage` checks L4 content against L2 (`L4.eta.depth` against
  `L2.depth` on time-matched segments), not only alignment (b1b5479, 316dd0b).
- `rerun_heading_ws` stage `L4`: L4-only rebuild of content-stale L4s (0052b61);
  fresh parallel pool per record, `run_L4_refresh_watchdog.sh` for hangs,
  backups written to `.part` and renamed when complete (c6b8f3d).
- `startup_puv` clears its temporaries (7d6a282).

## 2026-10-07

- **ENU declination**: `enu_to_buoy_frame.m`; the ENU branch of
  `PUV_raw_process` adds the IGRF declination and L1 stamps
  `rotation.coordSystem` and `rotation.declinationApplied` (53888d0). Test:
  `validation/test_enu_declination_closure.m`.
- **Tvalid in configs**: 12 configs set `cfg.qcOpts.Tvalid = [9 26]` on the
  line (the July reruns had injected it); QC defaults factored into
  `l1_qc_opts.m`; `validation/audit_L1_qcopts.m` (f995fca).
- `startup_puv` keeps `.claude/` worktrees, `.git`, `outputs` and `raw_cache`
  off the path; worktree copies had shadowed this checkout (f3159a0).
- **Heading rule**: nine records take the logged mount heading where the
  compass drifts (COR16B, TOR16A-D, TOR17A, TOR17C, TOR24S/MOP586_5m and _7m);
  the TOR16 `headingFix` is retired; `shared/heading_disputed_records.m` lists
  records with log and compass more than 10 deg apart (bde01b2, f357fe4,
  e2247c9). SIO24A reads `.VEC` with the corrected file prefix.
- L3 stamps the settling-velocity C2 used (01fab01).
- `scripts/rerun_heading_ws_2026_10_07.m`: staged catalog rebuild with
  preflight, before/after gates, raw-cache size checks and refusal to save on a
  silent CDIP fallback (5bc7c3e, 0c80de4, 66de47f, a529cf7);
  `scripts/rerun_enu_declination_2026_10_07.m` (53888d0, 49b73d9).
