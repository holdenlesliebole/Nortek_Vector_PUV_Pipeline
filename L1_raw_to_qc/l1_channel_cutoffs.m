function [F, info] = l1_channel_cutoffs(t, instr)
%L1_CHANNEL_CUTOFFS  Per-sample masks for a record-level pressure or thermistor cutoff.
%
%   [F, info] = l1_channel_cutoffs(t, instr)
%
% A sensor block that dies mid-record does not fail every sample. A wandering pressure
% transducer or thermistor spends part of its time inside the per-sample range gates of
% puv_channel_qc (valid_p: [pMed/2, 2 pMed]; valid_T: qcOpts.Tvalid), so some dead samples
% pass as valid. TOR23W MOP586_10m passed 7.8% of its dead pressure and 2.1% of its dead
% temperature that way (Paper_2/docs/RESULTS_nearbed_followup_2026-11-22.md, Test 6
% follow-up). A record-level cutoff closes the channel from a known failure time.
%
% INPUTS
%   t      [N x 1] datetime, the L1 sample times in UTC (tz-naive or 'UTC')
%   instr  config instrument struct. Optional fields, each a scalar datetime with
%          TimeZone 'UTC' and its source on its config line:
%            .pInvalidFrom  pressure invalid at and after this time
%            .TInvalidFrom  thermistor invalid at and after this time
%          Velocity has its own cutoff (instr.velInvalidFrom), applied at L2 and by
%          shared/l1_velocity_gap_mask.m; it is listed here only so a misspelling of any
%          of the three is caught.
%
% OUTPUTS
%   F     struct: .p, .T  [N x 1] logical, true = force the channel invalid
%   info  struct: .pInvalidFrom, .TInvalidFrom (NaT when absent), .nP, .nT (sample counts)
%
% Errors (fail closed): a cutoff that is not a scalar datetime, a cutoff with no TimeZone
% (a naive value would be read in whatever zone the reader assumes), and any instr field
% that looks like a cutoff but is not one of the three names (a misspelled cutoff would
% otherwise do nothing, silently).
%
% Author: Holden Leslie-Bole, 2026-12-03.

t = t(:);  N = numel(t);
F = struct('p', false(N,1), 'T', false(N,1));
info = struct('pInvalidFrom', NaT('TimeZone','UTC'), 'TInvalidFrom', NaT('TimeZone','UTC'), 'nP', 0, 'nT', 0);
if isempty(instr) || ~isstruct(instr), return, end

known = {'velInvalidFrom', 'pInvalidFrom', 'TInvalidFrom'};
fn = fieldnames(instr);
look = fn(~cellfun('isempty', regexpi(fn, 'invalid|cutoff', 'once')));
odd = setdiff(look, known);
if ~isempty(odd)
    error('l1_channel_cutoffs:unknownField', ...
        '%s: unrecognized cutoff-like field(s) %s; known: %s', ...
        lbl(instr), strjoin(odd, ', '), strjoin(known, ', '));
end

ch = {'p', 'pInvalidFrom', 'nP'; 'T', 'TInvalidFrom', 'nT'};
for k = 1:size(ch, 1)
    f = ch{k,2};
    if ~isfield(instr, f) || isempty(instr.(f)), continue, end
    c = instr.(f);
    if ~isdatetime(c) || ~isscalar(c)
        error('l1_channel_cutoffs:type', '%s: instr.%s must be a scalar datetime', lbl(instr), f);
    end
    if isnat(c), continue, end
    if isempty(c.TimeZone)
        error('l1_channel_cutoffs:noTimeZone', ...
            '%s: instr.%s has no TimeZone; write it as datetime(..., ''TimeZone'', ''UTC'')', lbl(instr), f);
    end
    tc = t;  cc = c;
    if isempty(tc.TimeZone), cc.TimeZone = 'UTC'; cc.TimeZone = ''; else, cc.TimeZone = tc.TimeZone; end
    m = tc >= cc;
    F.(ch{k,1}) = m;
    info.(f) = datetime(c, 'TimeZone', 'UTC');
    info.(ch{k,3}) = sum(m);
end
end

function s = lbl(instr)
    if isfield(instr, 'label'), s = char(instr.label); else, s = 'instrument'; end
end
