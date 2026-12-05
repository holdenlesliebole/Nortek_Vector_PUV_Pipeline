function test_l1_channel_cutoff()
%TEST_L1_CHANNEL_CUTOFF  Record-level pressure and thermistor cutoffs at L1.
%
% A sensor block that dies mid-record does not fail every sample: a wandering pressure
% transducer or thermistor spends part of its time inside the per-sample range gates
% (valid_p: [pMed/2, 2 pMed]; valid_T: cfg.qcOpts.Tvalid). TOR23W MOP586_10m passed 7.8% of
% its dead pressure and 2.1% of its dead temperature that way. Those samples are not only
% wrong in PUV.P and PUV.T; valid_T also decides tilt trust, the sound-speed rescale and
% the c(T) fit, so a leaked thermistor sample keeps an unrescaled velocity.
% instr.pInvalidFrom / instr.TInvalidFrom (datetime, UTC) close the channel from that time.
%
% Drives the real code: l1_channel_cutoffs (config -> per-sample masks) and
% puv_channel_qc (masks -> every QC decision). Synthetic 4-hour record at 2 Hz: healthy for
% the first 60%, then a dead sensor block whose pressure and thermistor wander, partly
% inside the gates; the Doppler stays healthy.
%
%   C1  valid_p false on every sample at/after pInvalidFrom; identical to the uncut call before
%   C2  valid_T and tilt_trusted false at/after TInvalidFrom
%   C3  on the dead tail (past the tilt window) every velocity sample is kept and rescaled to
%       c_true (factor c_true/c_rec); no pre-cutoff sample is rescaled
%   C4  every per-sample QC field before the earlier cutoff is identical to the uncut call
%   C5  no cutoff configured: qc identical to the 7-argument call (no-op property)
%   C6  l1_channel_cutoffs: counts; tz-naive time against a UTC cutoff; a cutoff with no
%       TimeZone, a misspelled *InvalidFrom field, or a non-scalar cutoff throws
% Breaks (each MUST make its check fail): cutoff one hour late (C1 fails); the leak
% scenario without a cutoff (C3 fails).
%
% Run:  >> startup_puv; test_l1_channel_cutoff
% 2026-12-03.

fprintf('\n=== test_l1_channel_cutoff ===\n');
rng(20261203);
fs = 2; N = round(fs*3600*4);
t0 = datetime(2023,12,25,0,0,0);                       % tz-naive, as L1 stores UTC
t  = t0 + seconds((0:N-1)'/fs);
qcOpts = struct('corrMin',70,'Tvalid',[9 26],'maxJump',Inf,'cFactorTol',0.002, ...
                'tiltStdMax',2,'tiltAbsMax',30,'tiltWindow',120);
cfg = struct();  pMed = 9.4;
cOfT = @(T) 1449.2 + 4.6*T - 0.055*T.^2 + 0.00029*T.^3;

% ---- synthetic record ----
DAT = zeros(N,15);
DAT(:,3) = 0.10*randn(N,1);  DAT(:,4) = 0.05*randn(N,1);  DAT(:,5) = 0.02*randn(N,1);
DAT(:,12:14) = 94;
DAT(:,15) = pMed + 0.3*sin(2*pi*(0:N-1)'/(fs*10));     % waves on a steady mean
SEN = zeros(N,14);  SEN(:,9) = 14.4;  SEN(:,11) = 78;  SEN(:,12) = 1.3;  SEN(:,13) = -0.2;
SEN(:,14) = 17.0 + 0.05*randn(N,1);  SEN(:,10) = cOfT(SEN(:,14));
dead = (round(0.6*N)+1:N)';
% Dead block: pressure random walk between 0 and 25 dBar (part of it inside [4.7, 18.8]),
% thermistor uniform in [-6, 30] C (part inside Tvalid), and the sound speed it drove.
DAT(dead,15) = min(max(cumsum(0.05*randn(numel(dead),1)) + 12, 0), 25);
Tdead = -6 + 36*rand(numel(dead),1);
SEN(dead,14) = Tdead;  SEN(dead,10) = cOfT(Tdead);
SEN(dead,12) = 1.3 + 5*sin((1:numel(dead))'/3);        % jittery tilt reading, frame still
tCut = t(dead(1));
instr = struct('label','SYN','pInvalidFrom',datetime(tCut,'TimeZone','UTC'), ...
               'TInvalidFrom',datetime(tCut,'TimeZone','UTC'));

ok = true;
% ---- C6: the config -> mask function ----
[F, info] = l1_channel_cutoffs(t, instr);
ok = rep('C6a counts: both channels cut on the dead block', ...
    isequal(find(F.p), dead) && isequal(find(F.T), dead) && info.nP == numel(dead) && info.nT == numel(dead), info.nP) && ok;
tz = t;  tz.TimeZone = 'UTC';
Fz = l1_channel_cutoffs(tz, instr);
ok = rep('C6b UTC-zoned time gives the same mask', isequal(Fz.p, F.p) && isequal(Fz.T, F.T), sum(Fz.p)) && ok;
I0 = struct('label','SYN');  F0 = l1_channel_cutoffs(t, I0);
ok = rep('C6c no cutoff fields: masks all false', ~any(F0.p) && ~any(F0.T), sum(F0.p | F0.T)) && ok;
ok = rep('C6d cutoff without TimeZone throws', throws(@() l1_channel_cutoffs(t, setf(instr,'TInvalidFrom',tCut))), 1) && ok;
ok = rep('C6e misspelled field (TInvalidFrm) throws', throws(@() l1_channel_cutoffs(t, setf(I0,'TInvalidFrm',instr.TInvalidFrom))), 1) && ok;
ok = rep('C6f non-scalar cutoff throws', throws(@() l1_channel_cutoffs(t, setf(I0,'pInvalidFrom',[instr.pInvalidFrom; instr.pInvalidFrom]))), 1) && ok;

% ---- puv_channel_qc with and without the cutoff ----
q0 = puv_channel_qc(DAT, SEN, fs, pMed, cfg, qcOpts, 'SYN');            % today's behavior
qC = puv_channel_qc(DAT, SEN, fs, pMed, cfg, qcOpts, 'SYN', F);
leakP = mean(q0.valid_p(dead));  leakT = mean(q0.valid_T(dead));
fprintf('  leak without cutoff: %.1f%% of dead pressure and %.1f%% of dead temperature pass\n', 100*leakP, 100*leakT);
ok = rep('S0  the scenario leaks (otherwise the test has no teeth)', leakP > 0.05 && leakT > 0.05, leakT) && ok;

live = (1:dead(1)-1)';
c1 = @(q, Fm) ~any(q.valid_p(Fm.p)) && isequal(q.valid_p(~Fm.p), q0.valid_p(~Fm.p));
ok = rep('C1  valid_p false from pInvalidFrom, unchanged before', c1(qC, F), sum(qC.valid_p(dead))) && ok;
ok = rep('C2  valid_T and tilt_trusted false from TInvalidFrom', ...
    ~any(qC.valid_T(dead)) && ~any(qC.tilt_trusted(dead)), sum(qC.valid_T(dead))) && ok;
% Interior of the dead tail (past the tilt-variability window that straddles the onset):
% a dead sensor block must not kill healthy Doppler velocity, and every such sample is
% rescaled. Today a leaked thermistor sample makes the jittery tilt reading "trusted", so
% that sample's velocity is dropped instead.
deadInt = dead(qcOpts.tiltWindow+1:end);
c3 = @(q) all(q.valid_vel(deadInt)) ...
          && all(abs(double(q.vel_c_factor(deadInt)) - q.c_true ./ SEN(deadInt,10)) < 1e-5) ...
          && all(q.vel_c_factor(live) == 1);
ok = rep('C3  dead-tail velocity kept and rescaled; nothing rescaled before', c3(qC), sum(qC.valid_vel(deadInt))) && ok;
fn = {'valid_corr','valid_p','valid_tilt','valid_T','present','tilt_trusted','valid_vel', ...
      'valid_joint','vel_c_factor','vel_c_corrected','vel_rotation_static'};
same = true;
for k = 1:numel(fn), same = same && isequaln(qC.(fn{k})(live), q0.(fn{k})(live)); end
ok = rep('C4  every per-sample field before the cutoff unchanged', same, numel(live)) && ok;
q7 = puv_channel_qc(DAT, SEN, fs, pMed, cfg, qcOpts, 'SYN', F0);
ok = rep('C5  empty cutoff = 7-argument call (all fields)', isequaln(q7, q0), 1) && ok;

% ---- breaks: each must make its check fail ----
Ilate = instr;  Ilate.pInvalidFrom = instr.pInvalidFrom + hours(1);
Fl = l1_channel_cutoffs(t, Ilate);
ql = puv_channel_qc(DAT, SEN, fs, pMed, cfg, qcOpts, 'SYN', Fl);
ok = rep('B1  cutoff 1 h late: C1 on the true dead block fails', ~c1(ql, F), sum(ql.valid_p(dead))) && ok;
ok = rep('B2  no cutoff (today): C3 fails', ~c3(q0), sum(~q0.valid_vel(deadInt))) && ok;

fprintf('\n%s\n', repmat('-', 1, 50));
if ok, fprintf('ALL PASS\n'); else, error('test_l1_channel_cutoff:FAIL', 'assertion failed'); end
end

% ----------------------------------------------------------------------
function s = setf(s, f, v), s.(f) = v; end

function tf = throws(fh)
    try, fh(); tf = false; catch, tf = true; end
end

function ok = rep(name, cond, val)
    ok = logical(cond);
    if ok, s = 'PASS'; else, s = 'FAIL'; end
    fprintf('  [%s] %-62s %.4g\n', s, name, double(val));
end
