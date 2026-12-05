% REBUILD_TOR23W10M_PTCUTOFF_2026_12_03  Apply the record-level pressure and thermistor
% cutoffs (instr.pInvalidFrom, instr.TInvalidFrom = 2023-12-25 10:00 UTC) to TOR23W
% MOP586_10m and rebuild its L1, L2, L3, L4, then the TOR23W L4_xspec.
%
% Why: the sensor block failed in the 10:00 UTC hour of 25 Dec 2023 (pressure 0-319 dBar,
% thermistor -7 to 41 C; config line has the raw-file evidence). The per-sample gates passed
% 7.8% of the dead pressure and 2.1% of the dead temperature. Those samples sit in PUV.P and
% PUV.T, feed L2 Tmean and L3 T_used/nu/ws/theta_cr, and, because valid_T decides tilt trust
% and the sound-speed rescale, drop or leave unrescaled some Phase A velocity (25 Dec 10:00 to
% 30 Dec 03:00, the healthy-Doppler window that L1 rescues). Unlike the 2026-11-19 velocity
% cutoff, this one acts in L1, so L1 is rebuilt from raw.
%
% Raw: raw_cache/TOR23W/Torrey20231114-20240118/MOP586_10m16306 (.dat/.sen/.hdr copied from
% /Volumes/group/PUV_data/Vector on 2026-12-03, 1.85 GB). EXPIRES with the backup below.
%
% Run from the repo root, one stage at a time:
%   stage = 'build'                  build, gate, then back up and save L1-L4 with provenance
%   stage = 'build'; breakLate = 1   break test: cutoffs at 11:00 instead; G1b MUST FAIL;
%                                    never saves
%   stage = 'xspec'                  rebuild outputs/L4_xspec/TOR23W/xspec.mat
%
% GATES (fixed 2026-12-03 before any real-data run; never loosened after a failure)
%   G0  config pInvalidFrom and TInvalidFrom are both 2023-12-25 10:00:00 UTC (skipped for the
%       break test).
%   G1a CONTROL: L1 rebuilt from raw with the cutoffs removed equals the stored L1 (every field
%       within TOL, except prov). If not, stop: the stored L1 is not reproducible from this
%       code and raw, and the cutoff's effect cannot be separated from that drift.
%   G1b L1 with cutoffs vs the control: identical time; every field identical on samples before
%       10:00 (qc.Tref and qc.channelCutoff excepted, reported); from 10:00 on, qc.valid_p and
%       qc.valid_T all false and P and T all NaN. Reported, not gated: velocity-valid count
%       and samples whose U/V/W changed in 25 Dec 10:00 - 30 Dec 03:00, max |dU|, Tref.
%   G2  L2: time and shorenormal identical to stored; every field within TOL on segments
%       centred before 10:00; no segment centred after 10:00 gains segValid_p or segValid.
%       Fields that moved on later segments are reported.
%   G3  L3: every field within TOL on L2.segValid segments; the record-median fallback
%       temperature moves by < 0.05 C; storm events identical. Everything else that moved
%       is reported.
%   G4  L4: identity-aligned to the new L2; eta and bispectra within TOL on segments centred
%       before 10:00. Everything else that moved is reported.
%   TOL: |a - b| <= 1e-9 max(|a|,|b|) + 1e-12 max|a|, identical NaN and Inf placement.
%   POST HOC G1a CORRECTION (2026-12-03, found by the first break-test run, before any real
%      run): two fields are absent from the stored L1 by construction. qc.channelCutoff is the
%      field this change adds. qc.beamstep.opts.flagWhenNoDelta is an option added to
%      vector_beam_step_correct on 2026-11-14, after this L1 was built (2026-11-14T16:37Z); its
%      default is false, and it acts only when Delta cannot be estimated (here Delta = 1.4285
%      m/s, estimated). Both are removed from the control before the comparison, and
%      flagWhenNoDelta is asserted false. No tolerance changed. The same run also differed on
%      head.* and every velocity because the raw cache lacked the .VEC (head matrix from .hdr
%      alone, 4.96e-5 from hdr+vec); the .VEC was then copied, and G1a is unchanged for that.
%      With the .VEC in place the only remaining difference was head.info.hdrFile/vecFile, the
%      absolute path of the raw cache (raw_cache_rebuild_20261113 then, raw_cache now); those two
%      are compared by file name only.
%   POST HOC G1b CORRECTION (2026-12-03, found by the break test before any real run): the
%      break run failed G1b on the intended checks (valid_p/valid_T true and P/T finite after
%      10:00) and also on qc.beamstep.Delta, DeltaIQR, nDeltaEdges and counts.*. Those are
%      record-level statistics estimated from every velocity-valid sample, so restoring Phase A
%      velocity moves them by construction; they are not per-sample fields of the pre-cutoff
%      window. qc.beamstep is removed from the pre-cutoff identity check and its old and new
%      values are reported. Per-sample velocity and qc.vel_beamstep_k before 10:00 stay gated
%      (they did not differ in the break run). No tolerance changed.
%
% Backup before saving: outputs/_pre_tor23w10m_PTcutoff_backup_2026-12-03/ (L1-L4 and xspec of
% this record, about 0.6 GB). EXPIRES: delete, with the raw cache, once the rebuild is verified
% and pushed to reefbreak, and record the deletion in the catalog-change entry.

repoRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(repoRoot, 'startup_puv.m'));
if ~exist('stage', 'var'), error('set stage = ''build'' | ''xspec'''); end
if ~exist('breakLate', 'var'), breakLate = 0; end
outRoot = fullfile(repoRoot, 'outputs');
dep = 'TOR23W'; lab = 'MOP586_10m';
tCutUTC = datetime(2023,12,25,10,0,0,'TimeZone','UTC');
tCut = tCutUTC; tCut.TimeZone = '';                       % L1 time is tz-naive UTC
tPhaseAend = datetime(2023,12,30,3,0,0);
bkRoot = fullfile(outRoot, '_pre_tor23w10m_PTcutoff_backup_2026-12-03');
logF = fullfile(outRoot, '_logs', 'tor23w10m_PTcutoff_2026-12-03.log');

reg = deployment_registry(); fh = reg(dep); cfg = fh();
cfg.localDataRoot = fullfile(repoRoot, 'raw_cache', dep);
instr = cfg.instruments(strcmp({cfg.instruments.label}, lab));
f1 = fullfile(outRoot,'L1',dep,[lab '_processed.mat']); f2 = fullfile(outRoot,'L2',dep,[lab '_L2.mat']);
f3 = fullfile(outRoot,'L3',dep,[lab '_L3.mat']);        f4 = fullfile(outRoot,'L4',dep,[lab '_L4.mat']);
fx = fullfile(outRoot,'L4_xspec',dep,'xspec.mat');

switch stage
case 'build'
    if breakLate
        instr.pInvalidFrom = tCutUTC + hours(1); instr.TInvalidFrom = tCutUTC + hours(1);
        fprintf('BREAK TEST: cutoffs 11:00 UTC; G1b must fail; nothing is saved\n');
    elseif ~isequal(instr.pInvalidFrom, tCutUTC) || ~isequal(instr.TInvalidFrom, tCutUTC)
        error('G0: config cutoffs are %s / %s, expected %s', string(instr.pInvalidFrom), string(instr.TInvalidFrom), string(tCutUTC));
    end
    msgs = {};
    try
        q = load(f1,'PUV'); P1o = q.PUV; clear q
        % ---- G1a: control ----
        I0 = rmfield(instr, {'pInvalidFrom','TInvalidFrom'});
        P1c = PUV_raw_process(I0, cfg);
        if ~isequal(P1c.qc.beamstep.opts.flagWhenNoDelta, false), error('G1a: flagWhenNoDelta is not false'); end
        Cc = strip(P1c); Cc.qc = rmfield(Cc.qc, 'channelCutoff');
        Cc.qc.beamstep.opts = rmfield(Cc.qc.beamstep.opts, 'flagWhenNoDelta');
        Oc = strip(P1o);
        for hf = {'hdrFile','vecFile'}
            [~, n1, e1] = fileparts(Oc.head.info.(hf{1})); Oc.head.info.(hf{1}) = [n1 e1];
            [~, n2, e2] = fileparts(Cc.head.info.(hf{1})); Cc.head.info.(hf{1}) = [n2 e2];
        end
        bad = cmp_tol(Oc, Cc, {}, 'L1.');  clear Cc Oc
        if ~isempty(bad), error('G1a control L1 differs from stored: %s', strjoin(bad, ', ')); end
        msgs{end+1} = sprintf('G1a ok: control L1 reproduces stored (%d samples)', numel(P1c.time));
        % ---- G1b: cutoffs ----
        P1 = PUV_raw_process(instr, cfg);
        t = P1.time(:); N = numel(t);
        if ~isequal(t, P1c.time(:)), error('G1b: time differs from control'); end
        pre = find(t < tCut); post = t >= tCut;
        A = strip(P1c); B = strip(P1);
        bsO = P1c.qc.beamstep; bsN = P1.qc.beamstep;
        A.qc = rmfield(A.qc, intersect(fieldnames(A.qc), {'Tref','channelCutoff','beamstep'}));
        B.qc = rmfield(B.qc, intersect(fieldnames(B.qc), {'Tref','channelCutoff','beamstep'}));
        bad = cmp_subset(A, B, pre, N, {}, 'L1.');
        if any(P1.qc.valid_p(post)) || any(P1.qc.valid_T(post)), bad{end+1} = 'valid_p/valid_T true after 10:00'; end
        if ~all(isnan(P1.P(post))) || ~all(isnan(P1.T(post))), bad{end+1} = 'P/T finite after 10:00'; end
        if ~isempty(bad), error('G1b L1 gate: %s', strjoin(bad, ', ')); end
        if breakLate, error('BREAK TEST PASSED G1b (it must not)'); end
        ph = t >= tCut & t < tPhaseAend;
        vo = P1c.qc.valid_vel(ph); vn = P1.qc.valid_vel(ph);
        U0 = P1c.BuoyCoord.U(ph); U1 = P1.BuoyCoord.U(ph);
        chg = ~(U0 == U1 | (isnan(U0) & isnan(U1)));
        both = isfinite(U0) & isfinite(U1);
        msgs{end+1} = sprintf(['G1b ok: before 10:00 identical (%d samples); after: P and T NaN (%d). Phase A: ' ...
            'velocity-valid %d -> %d samples of %d; U changed on %d (both finite %d, max |dU| %.4f m/s, median |dU|/|U| %.4f); ' ...
            'Tref %.4f -> %.4f C; leaked P %d, leaked T %d'], numel(pre), sum(post), sum(vo), sum(vn), sum(ph), ...
            sum(chg), sum(chg & both), max([0; abs(U1(chg & both) - U0(chg & both))]), ...
            median(abs(U1(chg & both) - U0(chg & both)) ./ abs(U0(chg & both)), 'omitnan'), ...
            P1c.qc.Tref, P1.qc.Tref, sum(P1c.qc.valid_p(post)), sum(P1c.qc.valid_T(post)));
        msgs{end+1} = sprintf('G1b beamstep (record-level, reported): Delta %.4f -> %.4f m/s, nDeltaEdges %d -> %d, status %s -> %s', ...
            bsO.Delta, bsN.Delta, bsO.nDeltaEdges, bsN.nDeltaEdges, bsO.status, bsN.status);
        clear P1c A B U0 U1

        % ---- G2 ----
        q = load(f2,'L2'); L2o = q.L2; q = load(f3,'L3'); L3o = q.L3; q = load(f4,'L4'); L4o = q.L4; clear q
        L2 = PUV_L2_spectral(P1, instr, struct());
        bad = {};
        if ~isequal(L2.time, L2o.time), bad{end+1} = 'time'; end
        if ~isequaln(L2.shorenormal, L2o.shorenormal), bad{end+1} = 'shorenormal'; end
        ts = L2.time(:); if ~isempty(ts.TimeZone), ts.TimeZone = ''; end
        nSeg = numel(ts); Aseg = find(ts < tCut);
        bad = [bad, cmp_subset(L2o, L2, Aseg, nSeg, {'prov'}, 'L2.')];
        late = ts > tCut;
        if any(L2.segValid_p(late) & ~L2o.segValid_p(late)), bad{end+1} = 'a late segment gained segValid_p'; end
        if any(L2.segValid(late) & ~L2o.segValid(late)), bad{end+1} = 'a late segment gained segValid'; end
        if ~isempty(bad), error('G2 L2 gate: %s', strjoin(bad, ', ')); end
        moved2 = cmp_tol(L2o, L2, {'prov'}, 'L2.');
        msgs{end+1} = sprintf('G2 ok: %d segments before 10:00 unchanged; segValid %d -> %d, segValid_vel %d -> %d, segValid_p %d -> %d; moved after: %s', ...
            numel(Aseg), sum(L2o.segValid), sum(L2.segValid), sum(L2o.segValid_vel), sum(L2.segValid_vel), ...
            sum(L2o.segValid_p), sum(L2.segValid_p), ternary(isempty(moved2), 'none', strjoin(moved2, ',')));

        % ---- G3 ----
        Tvalid = l1_qc_opts(cfg).Tvalid;
        L3 = PUV_L3_bands(L2); L3 = PUV_L3_storms(L3, L2);
        L3 = PUV_L3_transport(L3, L2, struct('Tvalid', Tvalid)); L3 = PUV_L3_currents(L3, L2, l3_currents_opts(cfg));
        sv = find(L2.segValid(:));
        bad = cmp_subset(rmfield(L3o, intersect(fieldnames(L3o), {'prov','transport_params','events','tidal','subtidal'})), ...
                         rmfield(L3,  intersect(fieldnames(L3),  {'prov','transport_params','events','tidal','subtidal'})), sv, numel(L3.time), {}, 'L3.');
        if isfield(L3o,'events') && ~isequaln(L3o.events, L3.events), bad{end+1} = 'events'; end
        dFb = abs(L3.transport_params.T_source.record_fallback_value - L3o.transport_params.T_source.record_fallback_value);
        if ~(dFb < 0.05), bad{end+1} = sprintf('fallback T moved %.4f C', dFb); end
        if ~isempty(bad), error('G3 L3 gate: %s', strjoin(bad, ', ')); end
        moved3 = cmp_tol(L3o, L3, {'prov'}, 'L3.');
        msgs{end+1} = sprintf('G3 ok: %d valid segments equal; fallback T %.4f -> %.4f C; moved elsewhere: %s', numel(sv), ...
            L3o.transport_params.T_source.record_fallback_value, L3.transport_params.T_source.record_fallback_value, ...
            ternary(isempty(moved3), 'none', strjoin(moved3, ',')));

        % ---- G4 ----
        L4 = build_L4(P1, L2, instr);
        [~, info] = l4_l2_index_map(L2, L4);
        bad = {};
        if ~info.identity, bad{end+1} = 'not identity-aligned'; end
        bad = [bad, cmp_subset(struct('eta', L4o.eta, 'bispectra', L4o.bispectra), ...
                               struct('eta', L4.eta,  'bispectra', L4.bispectra), Aseg, nSeg, {}, 'L4.')];
        if ~isempty(bad), error('G4 L4 gate: %s', strjoin(bad, ', ')); end
        moved4 = cmp_tol(L4o, L4, {'builtAt','prov'}, 'L4.');
        msgs{end+1} = sprintf('G4 ok; L4 fields moved: %s', ternary(isempty(moved4), 'none', strjoin(unique(regexprep(moved4, '^(L4\.[^.]+).*', '$1')), ',')));
    catch ME
        s = sprintf('%s %s PTcutoff build FAILED: %s', dep, lab, ME.message);
        fprintf(2, '%s\n', s);
        fprintf(2, '%s\n', getReport(ME, 'extended', 'hyperlinks', 'off'));
        for k = 1:numel(msgs), fprintf(2, '  (before failure) %s\n', msgs{k}); end
        if ~breakLate, append_log(logF, s); end
        return
    end

    % ---- backup, then save parents first ----
    for f = {f1, f2, f3, f4, fx}
        rel = extractAfter(f{1}, [outRoot filesep]); dst = fullfile(bkRoot, rel);
        if ~isfolder(fileparts(dst)), mkdir(fileparts(dst)); end
        if ~isfile(dst), copyfile(f{1}, dst); copyfile([f{1} '.prov.json'], [dst '.prov.json']); end
    end
    save_with_provenance(f1, 'L1', 'PUV', P1, [], instr);
    save_with_provenance(f2, 'L2', 'L2', L2, struct('level','L1','path',f1), instr);
    save_with_provenance(f3, 'L3', 'L3', L3, struct('level','L2','path',f2), instr);
    save_with_provenance(f4, 'L4', 'L4', L4, struct('level','L2','path',f2), instr);
    s = sprintf('%s %s PTcutoff build PASS | %s', dep, lab, strjoin(msgs, ' | '));
    fprintf('%s\n', s); append_log(logF, s);

case 'xspec'
    lg = fileread(logF);
    if ~contains(lg, 'PTcutoff build PASS'), error('xspec stage refused: no build PASS in %s', logF); end
    s = rebuild_xspec_prov(dep, outRoot);
    append_log(logF, s);
otherwise
    error('unknown stage %s', stage);
end

% ======================================================================
function S = strip(S)
    if isfield(S, 'prov'), S = rmfield(S, 'prov'); end
end

function append_log(f, s)
    fid = fopen(f, 'a'); fprintf(fid, '%s  %s\n', char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), s); fclose(fid);
end

function bad = cmp_subset(A, B, idx, nSeg, skip, prefix)
% As in rebuild_tor23w10m_cutoff_2026_11_19.m: arrays and cells with a dimension of length
% nSeg are compared only on idx along that dimension.
    bad = {};
    for f = setdiff(union(fieldnames(A), fieldnames(B)), skip)'
        k = f{1};
        if ~isfield(A, k) || ~isfield(B, k), bad{end+1} = [prefix k ' (presence)']; continue, end %#ok<AGROW>
        a = A.(k); b = B.(k);
        if isstruct(a) && isstruct(b) && isscalar(a) && isscalar(b)
            bad = [bad, cmp_subset(a, b, idx, nSeg, {}, [prefix k '.'])]; %#ok<AGROW>
            continue
        end
        if ~isequal(size(a), size(b)), bad{end+1} = [prefix k ' (size)']; continue, end %#ok<AGROW>
        d = find(size(a) == nSeg, 1, 'last');
        if ~isempty(d) && (isnumeric(a) || islogical(a) || iscell(a) || isdatetime(a))
            sub = repmat({':'}, 1, ndims(a)); sub{d} = idx;
            a = a(sub{:}); b = b(sub{:});
        end
        if (isnumeric(a) || islogical(a)) && (isnumeric(b) || islogical(b))
            if ~isequal(class(a), class(b)) || ~within_tol(a, b), bad{end+1} = [prefix k]; end %#ok<AGROW>
        elseif ~isequaln(a, b)
            bad{end+1} = [prefix k]; %#ok<AGROW>
        end
    end
end

function bad = cmp_tol(A, B, skip, prefix)
    bad = {};
    for f = setdiff(union(fieldnames(A), fieldnames(B)), skip)'
        k = f{1};
        if ~isfield(A, k) || ~isfield(B, k), bad{end+1} = [prefix k ' (presence)']; continue, end %#ok<AGROW>
        a = A.(k); b = B.(k);
        if isstruct(a) && isstruct(b) && isscalar(a) && isscalar(b)
            bad = [bad, cmp_tol(a, b, {}, [prefix k '.'])]; %#ok<AGROW>
        elseif (isnumeric(a) || islogical(a)) && (isnumeric(b) || islogical(b))
            if ~isequal(size(a), size(b)) || ~isequal(class(a), class(b)) || ~within_tol(a, b), bad{end+1} = [prefix k]; end %#ok<AGROW>
        elseif ~isequaln(a, b)
            bad{end+1} = [prefix k]; %#ok<AGROW>
        end
    end
end

function ok = within_tol(a, b)
    a = double(a(:)); b = double(b(:));
    if ~isequal(isnan(a), isnan(b)), ok = false; return, end
    ia = isinf(a); ib = isinf(b);
    if ~isequal(ia, ib) || ~isequal(a(ia), b(ib)), ok = false; return, end
    m = isfinite(a); a = a(m); b = b(m);
    if isempty(a), ok = true; return, end
    ok = all(abs(a - b) <= 1e-9 * max(abs(a), abs(b)) + 1e-12 * max(abs(a)));
end

function L4 = build_L4(PUV, L2, instr)
% As PUV_L4_driver (copied from rebuild_tor23w10m_cutoff_2026_11_19.m).
    velGap = l1_velocity_gap_mask(PUV, instr);
    if any(velGap)
        PUV.BuoyCoord.U(velGap) = NaN; PUV.BuoyCoord.V(velGap) = NaN; PUV.BuoyCoord.W(velGap) = NaN;
    end
    L4 = struct();
    L4.eta = PUV_L4_eta(PUV, L2);
    L4.ref = PUV_L4_reflection(PUV, L2, L4.eta);
    L4.bispectra = PUV_L4_bispectra(L4.eta.eta_total, L2, struct('useParallel', false));
    L4.moments = PUV_L4_moments(L2);
    L4.pdf = PUV_L4_velocity_pdf(PUV, L2);
    L4.boundwave = PUV_L4_boundwave(L4.eta, L2, PUV);
    L4.reflection_free = PUV_L4_reflection_free(PUV, L2, L4.eta, L4.boundwave);
    L4.label = PUV.label; L4.deploymentName = PUV.deploymentName;
    L4.LATLON = PUV.LATLON; L4.doffp = PUV.doffp; L4.shorenormal = L2.shorenormal;
    if isfield(L2,'mopStation'), L4.mopStation = L2.mopStation; end
    L4.builtAt = datetime('now');
end

function s = rebuild_xspec_prov(dep, outRoot)
% Copied from rebuild_tor23w10m_cutoff_2026_11_19.m.
    fprintf('\n[xspec+prov] %s\n', dep);
    try
        xf = fullfile(outRoot,'L4_xspec',dep,'xspec.mat');
        q = load(xf, 'L4xs'); old = q.L4xs; clear q
        l4 = dir(fullfile(outRoot,'L4',dep,'*_L4.mat'));
        paths = arrayfun(@(z) fullfile(z.folder,z.name), l4, 'UniformOutput', false);
        L4xs = PUV_L4_xspec(paths, struct());
        moved = cmp_tol(rmfield(old, intersect(fieldnames(old), {'prov','builtAt'})), ...
                        rmfield(L4xs, intersect(fieldnames(L4xs), {'prov','builtAt'})), {}, '');
        prov = build_provenance('L4_xspec', L4xs, struct('level', repmat({'L4'},1,numel(paths)), 'path', paths'));
        L4xs.prov = prov; save(xf, 'L4xs', '-v7.3');
        q = load(xf, 'L4xs'); if ~isequaln(q.L4xs, L4xs), error('reload mismatch'); end
        write_prov_sidecar(xf, prov);
        s = sprintf('%-7s xspec PASS rebuilt with provenance, %d pairs; fields moved: %s', dep, numel(L4xs.pairs), ternary(isempty(moved), 'none', strjoin(moved, ',')));
    catch ME
        s = sprintf('%-7s xspec FAILED: %s', dep, ME.message);
        fprintf(2, '  FAIL: %s\n', ME.message);
    end
    fprintf('  %s\n', s);
end

function s = ternary(c, a, b), if c, s = a; else, s = b; end, end
