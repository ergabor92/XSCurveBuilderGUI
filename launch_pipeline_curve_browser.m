function fig = launch_pipeline_curve_browser(q_cell, I_cell, labels, titleStr, showOffsetButton, bgSubInfo, mergeSubInfo)
%LAUNCH_PIPELINE_CURVE_BROWSER  Interactive curve browser for the
%Transmission SAXS/WAXS pipeline. Adapted from launch_curve_browser.m.
%version 1.6
%
%
%   Copyright (C) 2026 Gabor Ersek
%
%   This program is free software: you can redistribute it and/or modify
%   it under the terms of the GNU General Public License as published by
%   the Free Software Foundation, either version 3 of the License, or
%   (at your option) any later version.
%
%   This program is distributed in the hope that it will be useful,
%   but WITHOUT ANY WARRANTY; without even the implied warranty of
%   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
%   GNU General Public License for more details.
%
%   You should have received a copy of the GNU General Public License
%   along with this program.  If not, see <https://www.gnu.org/licenses/>.
%
% INPUTS
%   q_cell, I_cell   : 1xN cell arrays, each a numeric column vector.
%   labels           : 1xN cell array of curve names.
%   titleStr         : axes title.
%   showOffsetButton : true to show "Adjust Offsets..." button.
%   bgSubInfo        : (optional) struct for the Plot Single browser; enables
%                      the per-curve "Edit" buttons, Subtract All / Show All Raw:
%       .getMasterTable : @() -> current master table
%       .rowIdx         : 1xN master-table row index per curve (1 = background)
%       .detector       : 'lowQ' | 'midQ' | 'highQ'
%       .onChange       : ok = @(masterRowIdx, detector, newSubScale)
%                         (ok = false: change refused, browser is outdated)
%       .onRebinSmooth  : @(masterRowIdx, detector, BinNumber, isLog, SmoothWindow)
%       .registerRefreshFn : @(updateFn, fig) - registers updateFn(j, q_nm, I)
%       .getRawMatrix / .getSubMatrix / .getRawQMatrix : @() -> full-length arrays
%       .getProcessedCells : @() -> {q}, {I} of the samples (rebinned if set)
%       .wavelength_nm  : X-ray wavelength (0 = unknown, no 2theta axis)
%   mergeSubInfo     : (optional) struct for the Plot Merged browser; enables
%                      the per-curve "M" buttons and Show Components:
%       .getMasterTable : @() -> current master table
%       .rowIdx         : 1xN master-table row index per curve
%       .sampleType     : 1xN cell of 'full'|'SAXS'|'large_angle'|'lowQ_highQ'|
%                         'lowQ'|'midQ'|'highQ'  (detector combination of the curve)
%       .onChange       : [qNew, INew] = @(masterRowIdx, factorCol, newValue)
%                         (empty when refused because the browser is outdated)
%       .registerUpdateFn : @(updateFn, fig) - registers updateFn(j, q_nm, I)
%       .getComponents  : @(masterRow) -> struct of scaled component curves
%       .defaultJoinSAXS / .defaultJoinFull : join-point defaults (nm^-1)
%       .wavelength_nm  : as above
%   Both structs may also carry
%       .curveKeys      : 1xN cell of sample names (match curves on refresh)
%       .viewState      : view to restore (from getappdata(fig,'getViewState'))
%   The caller refreshes an open browser by reading its view state,
%   deleting the figure and opening a new one with .viewState set; child
%   windows (Edit, M, offsets, power law) are closed with the browser.
%
% Max 15 curves (matches the colorblind palette).

if nargin < 5, showOffsetButton = false; end
if nargin < 6, bgSubInfo    = []; end
if nargin < 7, mergeSubInfo = []; end

n = numel(I_cell);
if n > 15
    warning('launch_pipeline_curve_browser: %d curves passed, only first 15 will use unique colors.', n);
end

% Colorblind-friendly palette (same as launch_curve_browser.m)
colors = [0.00 0.45 0.74; 0.85 0.33 0.10; 0.93 0.69 0.13; 0.49 0.18 0.56;
          0.47 0.67 0.19; 0.30 0.75 0.93; 0.64 0.08 0.18; 0.00 0.62 0.45;
          0.90 0.62 0.00; 0.80 0.47 0.65; 0.20 0.20 0.20; 0.55 0.27 0.07;
          0.65 0.65 0.65; 0.40 0.00 0.40; 0.10 0.50 0.10];
if n > size(colors,1), colors = repmat(colors, ceil(n/size(colors,1)), 1); end
colors = colors(1:n, :);

active = true(n,1);
unit_fac = 1; unit_lbl = 'nm^{-1}'; unit_mode = 1;
% Wavelength (nm) needed for 2theta conversion; 0 = not available.
wavelength_nm = 0;
if ~isempty(bgSubInfo) && isfield(bgSubInfo, 'wavelength_nm')
    wavelength_nm = bgSubInfo.wavelength_nm;
elseif ~isempty(mergeSubInfo) && isfield(mergeSubInfo, 'wavelength_nm')
    wavelength_nm = mergeSubInfo.wavelength_nm;
end
crosshair_on = false; zoom_on = false; scale_n = 0;
xh_vline = []; xh_hline = []; xh_dot = [];
pl_overlays = [];

% Track whether the currently displayed data is normalised (counts/s/mm)
% or raw (counts). Merged browser always shows normalised; single-det
% browser starts normalised and can switch to raw via Show All Raw.
is_norm_view = ~isempty(bgSubInfo) || ~isempty(mergeSubInfo);

    function lbl = make_ylabel()
        % Build y-axis label matching current view (raw vs. normalised) and q-scaling.
        if scale_n == 0
            i_str = 'I';
            q_str = '';
        elseif unit_mode == 3
            % 2theta mode: label I × (2θ)^n; no separate unit string needed
            i_str = sprintf('I \\times (2\\theta)^{%g}', scale_n);
            q_str = '';
        else
            i_str = sprintf('I \\times q^{%g}', scale_n);
            % q exponent unit: e.g. nm^{-1} raised to power n -> nm^{-n}
            base = strrep(unit_lbl, '^{-1}', sprintf('^{-%g}', scale_n));
            q_str = [' ' base];
        end
        if is_norm_view
            lbl = sprintf('%s  (counts%s s^{-1} mm^{-1})', i_str, q_str);
        else
            if scale_n == 0
                lbl = 'I  (counts)';
            else
                lbl = sprintf('%s  (counts%s)', i_str, q_str);
            end
        end
    end

% Background-subtraction preview state, per curve (1D only - see widget below)
bg_handles = gobjects(n,1);
m_handles  = gobjects(n,1);

% Which curve (within THIS browser instance) corresponds to master-table
% row 1 (the fixed background) - empty if bgSubInfo not provided or the
% background row isn't part of this curve set.
bgCurveIdx = [];
if ~isempty(bgSubInfo)
    bgCurveIdx = find(bgSubInfo.rowIdx == 1, 1);
end

% ── Scrollable list spacing (data curves + power-law overlays) ─────────
DATA_SPACING = 1/7;              % one slot per data curve — tall enough for FontSize 12 + B/M buttons
PL_SPACING   = 2 * DATA_SPACING; % power-law rows are taller (2-line label + buttons)
GAP_BEFORE_PL = 0.5 * DATA_SPACING;

fig = figure('Name', sprintf('Curve Browser - %s', titleStr), 'Position', [80 80 1280 700]);
child_figs = gobjects(0);                       % Edit / M / offsets / power-law windows
set(fig, 'DeleteFcn', @(~,~) close_children());  % they refer to this browser's rows
curve_keys = labels;                            % sample identity used to restore the view
if ~isempty(bgSubInfo) && isfield(bgSubInfo,'curveKeys'),        curve_keys = bgSubInfo.curveKeys;    end
if ~isempty(mergeSubInfo) && isfield(mergeSubInfo,'curveKeys'),  curve_keys = mergeSubInfo.curveKeys; end
SW = 0.28;
sb = uipanel(fig, 'Units','normalized', 'Position',[0 0 SW 1], ...
    'Title','Controls', 'FontSize',12, 'FontWeight','bold');

sep = @(y) uicontrol(sb,'Style','text','Units','normalized', ...
    'Position',[0.02 y 0.96 0.003],'BackgroundColor',[0.6 0.6 0.6]);

% --- Curve list (scrollable: data curves + power-law overlays) ----------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.965 0.96 0.026], ...
    'String','Curves:','FontSize',12,'HorizontalAlignment','left','FontWeight','bold');
uicontrol(sb,'Style','pushbutton','String','All on','Units','normalized', ...
    'Position',[0.02 0.932 0.47 0.030],'FontSize',12,'Callback',@(~,~) set_all(true));
uicontrol(sb,'Style','pushbutton','String','All off','Units','normalized', ...
    'Position',[0.51 0.932 0.47 0.030],'FontSize',12,'Callback',@(~,~) set_all(false));

cb_panel = uipanel(sb,'Units','normalized','Position',[0.02 0.575 0.96 0.345], ...
    'BorderType','line','BackgroundColor',[1 1 1]);
scroll_panel = uipanel(cb_panel,'Units','normalized','Position',[0 0 0.95 1.0], ...
    'BorderType','none','BackgroundColor',[1 1 1]);
scroll_bar = [];

cb_handles = gobjects(n,1);
line_handles = gobjects(n,1);

reposition_list();   % places the n data-curve rows; sets scroll_panel height

% Register the live-update function with the caller so the main GUI can
% push data changes into this browser without re-opening it.
% updateCurveFromMain(j, qRaw_nm, IRaw) — j = browser curve index,
%   qRaw_nm in nm^-1 (browser applies unit_fac internally), IRaw = intensity.
if ~isempty(bgSubInfo) && isfield(bgSubInfo,'registerRefreshFn')
    bgSubInfo.registerRefreshFn(@updateCurveFromMain, fig);
end
if ~isempty(mergeSubInfo) && isfield(mergeSubInfo,'registerUpdateFn')
    mergeSubInfo.registerUpdateFn(@updateCurveFromMain, fig);
end

% Initialise the Edit button colours from the master-table SF values so the
% browser opens with the correct Edit* / Edit state.
initBButtonStates();

sep(0.565);

% --- Q units --------------------------------------------------------------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.535 0.30 0.026], ...
    'String','q units:','FontSize',12,'HorizontalAlignment','right');
unit_dropdown = uicontrol(sb,'Style','popupmenu','Units','normalized', ...
    'Position',[0.34 0.532 0.30 0.032], ...
    'String',{'nm^{-1}','A^{-1}','2\theta (deg)'},'Value',1,'FontSize',12,'Callback',@on_unit);
sep(0.520);

% --- Y-axis scaling ---------------------------------------------------------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.490 0.96 0.026], ...
    'String','Y-axis scaling:','FontSize',12,'HorizontalAlignment','left','FontWeight','bold');
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.462 0.30 0.026], ...
    'String','Plot I*q^n:','FontSize',12,'HorizontalAlignment','right');
scale_n_edit = uicontrol(sb,'Style','edit','Units','normalized', ...
    'Position',[0.34 0.462 0.20 0.026],'String','0','FontSize',12,'Callback',@on_scale_n);
sep(0.448);

% --- Q range -------------------------------------------------------------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.418 0.96 0.026], ...
    'String','q range:','FontSize',12,'HorizontalAlignment','left','FontWeight','bold');
[q_min_data, q_max_data, I_min_data, I_max_data] = compute_valid_limits();
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.390 0.20 0.022], ...
    'String','min:','FontSize',12,'HorizontalAlignment','right');
qmin_edit = uicontrol(sb,'Style','edit','Units','normalized', ...
    'Position',[0.24 0.390 0.35 0.026],'String',sprintf('%.4g',q_min_data), ...
    'FontSize',12,'Callback',@on_qrange);
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.358 0.20 0.022], ...
    'String','max:','FontSize',12,'HorizontalAlignment','right');
qmax_edit = uicontrol(sb,'Style','edit','Units','normalized', ...
    'Position',[0.24 0.358 0.35 0.026],'String',sprintf('%.4g',q_max_data), ...
    'FontSize',12,'Callback',@on_qrange);
sep(0.346);

% --- I range -------------------------------------------------------------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.318 0.96 0.026], ...
    'String','I range:','FontSize',12,'HorizontalAlignment','left','FontWeight','bold');
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.290 0.20 0.022], ...
    'String','min:','FontSize',12,'HorizontalAlignment','right');
Imin_edit = uicontrol(sb,'Style','edit','Units','normalized', ...
    'Position',[0.24 0.290 0.35 0.026],'String',sprintf('%.4g',I_min_data), ...
    'FontSize',12,'Callback',@on_Irange);
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.258 0.20 0.022], ...
    'String','max:','FontSize',12,'HorizontalAlignment','right');
Imax_edit = uicontrol(sb,'Style','edit','Units','normalized', ...
    'Position',[0.24 0.258 0.35 0.026],'String',sprintf('%.4g',I_max_data), ...
    'FontSize',12,'Callback',@on_Irange);
sep(0.246);

% --- Reset buttons ---------------------------------------------------------
uicontrol(sb,'Style','pushbutton','String','Reset X','Units','normalized', ...
    'Position',[0.02 0.210 0.47 0.030],'FontSize',12,'Callback',@on_reset_x);
uicontrol(sb,'Style','pushbutton','String','Reset Y','Units','normalized', ...
    'Position',[0.51 0.210 0.47 0.030],'FontSize',12,'Callback',@on_reset_y);
sep(0.198);

% --- Axis scales -----------------------------------------------------------
uicontrol(sb,'Style','text','Units','normalized','Position',[0.02 0.165 0.20 0.024], ...
    'String','X:','FontSize',12,'HorizontalAlignment','right');
xscale_dropdown = uicontrol(sb,'Style','popupmenu','Units','normalized', ...
    'Position',[0.24 0.162 0.35 0.026],'String',{'log','linear'},'Value',1,'FontSize',12,'Callback',@on_xscale);
uicontrol(sb,'Style','text','Units','normalized','Position',[0.62 0.165 0.10 0.024], ...
    'String','Y:','FontSize',12,'HorizontalAlignment','right');
yscale_dropdown = uicontrol(sb,'Style','popupmenu','Units','normalized', ...
    'Position',[0.74 0.162 0.24 0.026],'String',{'log','linear'},'Value',1,'FontSize',12,'Callback',@on_yscale);
sep(0.150);

% --- Interaction toggles -----------------------------------------------------
zoom_btn = uicontrol(sb,'Style','togglebutton','Units','normalized', ...
    'Position',[0.02 0.114 0.47 0.030],'String','Zoom','FontSize',12,'Callback',@on_zoom_toggle);
xhair_btn = uicontrol(sb,'Style','togglebutton','Units','normalized', ...
    'Position',[0.51 0.114 0.47 0.030],'String','Crosshair','FontSize',12,'Callback',@on_xhair_toggle);

% --- Bulk subtraction (RAW view only - mirrors what each "B" button does,
% applied to every curve at once using the CURRENT master-table factors) --
if ~isempty(bgSubInfo)
    uicontrol(sb,'Style','pushbutton','String','Subtract All','Units','normalized', ...
        'Position',[0.02 0.074 0.47 0.028],'FontSize',12,'Callback',@on_subtract_all);
    uicontrol(sb,'Style','pushbutton','String','Show All Raw','Units','normalized', ...
        'Position',[0.51 0.074 0.47 0.028],'FontSize',12,'Callback',@on_show_all_raw);
end

% --- Component overlay for merged browser ---------------------------------
comp_line_handles = {};   % cell of arrays of component line handles
comp_showing      = false;
comp_toggle_btn   = [];
if ~isempty(mergeSubInfo) && isfield(mergeSubInfo,'getComponents')
    comp_toggle_btn = uicontrol(sb,'Style','pushbutton', ...
        'String','Show Components','Units','normalized', ...
        'Position',[0.02 0.074 0.96 0.028],'FontSize',12, ...
        'BackgroundColor',[0.88 0.95 1.0],'Callback',@on_comp_toggle);
end

% --- Power-law overlay ----------------------------------------------------
uicontrol(sb,'Style','pushbutton','String','Add Power Law A/q^n','Units','normalized', ...
    'Position',[0.02 0.038 0.96 0.030],'FontSize',12,'FontWeight','bold', ...
    'BackgroundColor',[0.9 0.95 1],'Callback',@on_powerlaw);

% --- Offsets button (subtracted/merged only) ---------------------------------
if showOffsetButton
    uicontrol(sb,'Style','pushbutton','String','Adjust Offsets...','Units','normalized', ...
        'Position',[0.02 0.002 0.96 0.030],'FontSize',12,'FontWeight','bold', ...
        'BackgroundColor',[1 0.95 0.85],'Callback',@on_offsets);
end

% --- Axes ------------------------------------------------------------------
ax1 = axes(fig,'Units','normalized','Position',[SW+0.05, 0.13, 0.98-(SW+0.05), 0.78]);
hold(ax1,'on');
for k = 1:n
    qd = q_to_x(q_cell{k});
    yd = get_curve_data(k) .* (qd.^scale_n);
    line_handles(k) = plot(ax1, qd, yd, 'Color', colors(k,:), ...
        'LineWidth', 1.5, 'DisplayName', labels{k}, 'PickableParts', 'none');
end
set(ax1,'XScale','log','YScale','log');
xlabel(ax1, sprintf('q  (%s)', unit_lbl), 'FontSize',13);
ylabel(ax1, make_ylabel(), 'FontSize',13);
title(ax1, titleStr, 'FontSize',13);
grid(ax1,'on'); box(ax1,'on');
xlim(ax1, [q_min_data, q_max_data]);
ylim(ax1, [I_min_data, I_max_data]);
ax1.ButtonDownFcn = @on_axes_click;

xh_lbl = uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[SW+0.05, 0.02, 0.98-(SW+0.05), 0.06], ...
    'String','Crosshair OFF  |  Enable with toggle button', ...
    'FontSize',12,'HorizontalAlignment','center','BackgroundColor',[0.93 0.93 0.93]);

set(fig, 'WindowScrollWheelFcn', @on_mouse_wheel_global);
addlistener(ax1,'XLim','PostSet',@(~,~) sync_after_zoom());
addlistener(ax1,'YLim','PostSet',@(~,~) sync_after_zoom());

% View state: exposed for the caller, restored when the caller refreshes
% this browser after the data changed.
setappdata(fig, 'getViewState', @get_view_state);
vsIn = [];
if ~isempty(bgSubInfo) && isfield(bgSubInfo,'viewState'),       vsIn = bgSubInfo.viewState;    end
if ~isempty(mergeSubInfo) && isfield(mergeSubInfo,'viewState'), vsIn = mergeSubInfo.viewState; end
if ~isempty(vsIn), apply_view_state(vsIn); end

% ════════════════════════════════════════════════════════════════════════
%  Callbacks
% ════════════════════════════════════════════════════════════════════════

    function I = get_curve_data(k)
        I = I_cell{k};
    end

    function on_checkbox(src, ~)
        k = find(cb_handles == src);
        active(k) = logical(src.Value);
        vis = matlab.lang.OnOffSwitchState(active(k));
        if comp_showing
            % In component view the merged line is hidden; toggle component lines.
            if k <= numel(comp_line_handles)
                hArr = comp_line_handles{k};
                for hi = 1:numel(hArr)
                    if isgraphics(hArr(hi)), hArr(hi).Visible = vis; end
                end
            end
        else
            line_handles(k).Visible = vis;
        end
    end

    function set_all(state)
        active(:) = state;
        vis = matlab.lang.OnOffSwitchState(state);
        for k = 1:n
            cb_handles(k).Value = state;
            if comp_showing
                % Component view: toggle component lines, keep merged line hidden.
                if k <= numel(comp_line_handles)
                    hh = comp_line_handles{k};
                    for hi = 1:numel(hh)
                        if isgraphics(hh(hi)), hh(hi).Visible = vis; end
                    end
                end
            else
                line_handles(k).Visible = vis;
            end
        end
    end

    function on_scroll(src, ~)
        scroll_panel.Position(2) = -src.Value;
    end

    function on_mouse_wheel_global(~, event)
        if isempty(scroll_bar) || ~isvalid(scroll_bar), return; end
        cp = get(fig,'CurrentPoint');
        if cp(1) < SW
            scroll_range = scroll_bar.Max - scroll_bar.Min;
            new_val = scroll_bar.Value + event.VerticalScrollCount * 0.1 * scroll_range;
            scroll_bar.Value = max(scroll_bar.Min, min(scroll_bar.Max, new_val));
            on_scroll(scroll_bar, []);
        end
    end

    function on_scale_n(src, ~)
        val = str2double(src.String);
        if isnan(val)
            src.BackgroundColor = [1 0.8 0.8]; return;
        end
        src.BackgroundColor = [1 1 1];
        scale_n = val;
        for k = 1:n
            qd = q_to_x(q_cell{k});
            baseYk = get_curve_data(k) .* (qd.^scale_n);
            line_handles(k).YData = baseYk * getOffset(k);
        end
        ylabel(ax1, make_ylabel(), 'FontSize',13);
        refresh_overlays();
        on_reset_y();
    end

    function refresh_overlays()
        % Redraw everything that is not a data line (power laws, component
        % circles, crosshair) after a change of x-unit or q^n scaling.
        for p = 1:numel(pl_overlays)
            if isvalid(pl_overlays(p).line)
                qp = pl_overlays(p).qdom;
                pl_overlays(p).line.XData = qp;
                pl_overlays(p).line.YData = (pl_overlays(p).A ./ qp.^pl_overlays(p).n) .* (qp.^scale_n);
            end
        end
        if comp_showing
            for jj = 1:n, plotComponentsForCurve(jj); end
        end
        clear_crosshair();
    end

    function q_nm = x_to_q(xd, mode)
        % Inverse of q_to_x for a given unit mode (returns q in nm^-1).
        switch mode
            case 2, q_nm = xd * 10;
            case 3, q_nm = 4*pi .* sin(xd .* (pi/180) ./ 2) ./ wavelength_nm;
            otherwise, q_nm = xd;
        end
    end

    function on_unit(src, ~)
        old_mode  = unit_mode;
        unit_mode = src.Value;
        switch unit_mode
            case 1, unit_fac = 1;   unit_lbl = 'nm^{-1}';
            case 2, unit_fac = 0.1; unit_lbl = 'A^{-1}';
            case 3, unit_fac = 1;   unit_lbl = '2\theta (deg)';
        end
        % Guard: 2theta requires a known wavelength
        if unit_mode == 3 && wavelength_nm <= 0
            warndlg(['Wavelength not found in the data file header - ', ...
                'cannot convert to 2-theta.'], '2-theta unavailable');
            src.Value = old_mode;
            unit_mode = old_mode;
            switch unit_mode
                case 2,    unit_fac = 0.1; unit_lbl = 'A^{-1}';
                otherwise, unit_fac = 1;   unit_lbl = 'nm^{-1}';
            end
        end
        for k = 1:n
            qd = q_to_x(q_cell{k});
            line_handles(k).XData = qd;
            line_handles(k).YData = get_curve_data(k) .* (qd.^scale_n) * getOffset(k);
        end
        % Power-law overlays live in display units: move their domain to the
        % new unit and rescale A so the line passes through the same points
        % (exact for nm^-1 <-> A^-1, close for 2theta at small angles).
        if unit_mode ~= old_mode
            for p = 1:numel(pl_overlays)
                if ~isvalid(pl_overlays(p).line), continue; end
                x_old = pl_overlays(p).qdom;
                x_new = q_to_x(x_to_q(x_old, old_mode));
                pl_overlays(p).A    = pl_overlays(p).A * (x_new(1)/x_old(1))^pl_overlays(p).n;
                pl_overlays(p).qdom = x_new;
                if isvalid(pl_overlays(p).txt)
                    pl_overlays(p).txt.String = sprintf('PL #%d\nA=%.2g, n=%.2g', ...
                        p, pl_overlays(p).A, pl_overlays(p).n);
                end
            end
        end
        refresh_overlays();
        if unit_mode == 3
            xlabel(ax1, '2\theta  (deg)', 'FontSize', 13);
        else
            xlabel(ax1, sprintf('q  (%s)', unit_lbl), 'FontSize', 13);
        end
        ylabel(ax1, make_ylabel(), 'FontSize', 13);
        on_reset_x(); on_reset_y();
    end

    function xd = q_to_x(q_nm)
        % Convert q (nm^-1) to the currently selected x-axis unit.
        switch unit_mode
            case 1
                xd = q_nm;          % nm^{-1}, no change
            case 2
                xd = q_nm * 0.1;   % Å^{-1}
            case 3
                % 2theta in degrees: 2θ = 2·arcsin(q·λ/(4π))
                arg = min(q_nm .* wavelength_nm ./ (4*pi), 1);
                xd  = 2 .* asin(arg) .* (180/pi);
            otherwise
                xd = q_nm;
        end
    end

    function fac = getOffset(k)
        % Returns 10^offset for line k (1 if no offset set).
        ud = line_handles(k).UserData;
        if ~isempty(ud) && isstruct(ud) && isfield(ud,'offset')
            fac = 10^ud.offset;
        else
            fac = 1;
        end
    end

    function on_qrange(~, ~)
        v1 = str2double(qmin_edit.String);
        v2 = str2double(qmax_edit.String);
        ok = ~isnan(v1) && ~isnan(v2) && v1 > 0 && v2 > v1;
        c = [1 1 1]; if ~ok, c = [1 0.8 0.8]; end
        qmin_edit.BackgroundColor = c; qmax_edit.BackgroundColor = c;
        if ok, xlim(ax1,[v1,v2]); end
    end

    function on_Irange(~, ~)
        v1 = str2double(Imin_edit.String);
        v2 = str2double(Imax_edit.String);
        ok = ~isnan(v1) && ~isnan(v2) && v2 > v1;
        c = [1 1 1]; if ~ok, c = [1 0.8 0.8]; end
        Imin_edit.BackgroundColor = c; Imax_edit.BackgroundColor = c;
        if ok, ylim(ax1,[v1,v2]); end
    end

    function on_reset_x(~, ~)
        [qlo, qhi, ~, ~] = compute_valid_limits();
        xlim(ax1, [qlo, qhi]);
        qmin_edit.String = sprintf('%.4g', qlo);
        qmax_edit.String = sprintf('%.4g', qhi);
        qmin_edit.BackgroundColor = [1 1 1];
        qmax_edit.BackgroundColor = [1 1 1];
    end

    function on_reset_y(~, ~)
        allY = [];
        for k = 1:n
            if ~active(k), continue; end
            if comp_showing
                if k <= numel(comp_line_handles)
                    hh = comp_line_handles{k};
                    for hi = 1:numel(hh)
                        if isgraphics(hh(hi)) && strcmp(hh(hi).Visible,'on')
                            yd = hh(hi).YData;
                            allY = [allY, yd(yd > 0 & isfinite(yd))]; %#ok<AGROW>
                        end
                    end
                end
            else
                yd = line_handles(k).YData;
                allY = [allY, yd(yd > 0 & isfinite(yd))]; %#ok<AGROW>
            end
        end
        if ~isempty(allY)
            yl = [min(allY), max(allY)];
            ylim(ax1, yl);
            Imin_edit.String = sprintf('%.4g', yl(1));
            Imax_edit.String = sprintf('%.4g', yl(2));
            Imin_edit.BackgroundColor = [1 1 1];
            Imax_edit.BackgroundColor = [1 1 1];
        end
    end

    function on_xscale(src, ~)
        if src.Value == 1, set(ax1,'XScale','log'); else, set(ax1,'XScale','linear'); end
    end

    function on_yscale(src, ~)
        if src.Value == 1, set(ax1,'YScale','log'); else, set(ax1,'YScale','linear'); end
    end

    function on_zoom_toggle(src, ~)
        zoom_on = logical(src.Value);
        if zoom_on
            crosshair_on = false; xhair_btn.Value = 0;
            xhair_btn.BackgroundColor = get(0,'defaultUicontrolBackgroundColor');
            clear_crosshair();
            zoom(fig,'on');
            src.BackgroundColor = [0.7 0.9 0.7];
        else
            zoom(fig,'off');
            src.BackgroundColor = get(0,'defaultUicontrolBackgroundColor');
        end
    end

    function on_xhair_toggle(src, ~)
        crosshair_on = logical(src.Value);
        if crosshair_on
            zoom_on = false; zoom_btn.Value = 0;
            zoom_btn.BackgroundColor = get(0,'defaultUicontrolBackgroundColor');
            zoom(fig,'off');
            src.BackgroundColor = [0.7 0.85 1.0];
            xh_lbl.String = 'Move mouse over plot - snaps to nearest curve';
            set(fig, 'WindowButtonMotionFcn', @on_mouse_move);
        else
            src.BackgroundColor = get(0,'defaultUicontrolBackgroundColor');
            clear_crosshair();
            xh_lbl.String = 'Crosshair OFF  |  Enable with toggle button';
            set(fig, 'WindowButtonMotionFcn', '');
        end
    end

    function on_axes_click(~, evt)
        if ~crosshair_on, return; end
        snap_and_draw(evt.IntersectionPoint(1), evt.IntersectionPoint(2));
    end

    function on_mouse_move(~, ~)
        if ~crosshair_on || zoom_on, return; end
        cp = get(ax1,'CurrentPoint');
        qm = cp(1,1); Im = cp(1,2);
        xl = ax1.XLim; yl = ax1.YLim;
        if qm >= xl(1) && qm <= xl(2) && Im >= yl(1) && Im <= yl(2)
            snap_and_draw(qm, Im);
        end
    end

    function snap_and_draw(q_click, I_click)
        best_I = I_click; best_k = 0; best_dist = Inf;
        for k = 1:n
            if ~active(k), continue; end
            xd = line_handles(k).XData; yd = line_handles(k).YData;
            [~,xi] = min(abs(log10(max(xd,1e-30)) - log10(max(q_click,1e-30))));
            dist_k = abs(log10(max(yd(xi),1e-30)) - log10(max(I_click,1e-30)));
            if dist_k < best_dist, best_dist = dist_k; best_I = yd(xi); best_k = k; end
        end
        if best_k > 0
            % Plain-text label (uicontrol text does not render TeX)
            switch unit_mode
                case 2,    xs = sprintf('q = %.5g 1/A', q_click);   xv = 'q';
                case 3,    xs = sprintf('2theta = %.5g deg', q_click); xv = '2theta';
                otherwise, xs = sprintf('q = %.5g 1/nm', q_click);  xv = 'q';
            end
            if scale_n == 0
                xh_lbl.String = sprintf('Curve: %s  |  %s  |  I = %.5g', ...
                    labels{best_k}, xs, best_I);
            else
                xh_lbl.String = sprintf('Curve: %s  |  %s  |  I*%s^%g = %.5g', ...
                    labels{best_k}, xs, xv, scale_n, best_I);
            end
        end
        clear_crosshair();
        hold(ax1,'on');
        xh_vline = plot(ax1,[q_click q_click],ax1.YLim,'k--','LineWidth',0.8,'HitTest','off');
        xh_hline = plot(ax1,ax1.XLim,[best_I best_I],'k--','LineWidth',0.8,'HitTest','off');
        if best_k > 0
            xh_dot = plot(ax1,q_click,best_I,'o','MarkerSize',8,'LineWidth',2, ...
                'Color',colors(best_k,:),'MarkerFaceColor','w','HitTest','off');
        end
    end

    function clear_crosshair()
        delete(xh_vline); delete(xh_hline); delete(xh_dot);
        xh_vline = []; xh_hline = []; xh_dot = [];
    end

    function sync_after_zoom()
        if ~isvalid(qmin_edit), return; end
        qmin_edit.String = sprintf('%.4g',ax1.XLim(1));
        qmax_edit.String = sprintf('%.4g',ax1.XLim(2));
        Imin_edit.String = sprintf('%.4g',ax1.YLim(1));
        Imax_edit.String = sprintf('%.4g',ax1.YLim(2));
    end

    function [q_min, q_max, I_min, I_max] = compute_valid_limits()
        q_min = Inf; q_max = -Inf; I_min = Inf; I_max = -Inf;
        for kk = 1:n
            qd = q_to_x(q_cell{kk});
            yd = get_curve_data(kk) .* (qd.^scale_n);
            valid = yd > 0 & isfinite(yd) & isfinite(qd) & qd > 0;
            if any(valid)
                q_min = min(q_min, min(qd(valid)));
                q_max = max(q_max, max(qd(valid)));
                I_min = min(I_min, min(yd(valid)));
                I_max = max(I_max, max(yd(valid)));
            end
        end
        if isinf(q_min), q_min = 0.01; end
        if isinf(q_max), q_max = 100;  end
        if isinf(I_min), I_min = 1;    end
        if isinf(I_max), I_max = 1e6;  end
    end

    function on_offsets(~, ~)
        % baseY(k): live closure — always computes I*q^n from current
        % I_cell, q_cell, scale_n, unit_mode regardless of when it is called.
        function yd = baseY(k)
            qd = q_to_x(q_cell{k});
            yd = get_curve_data(k) .* (qd .^ scale_n);
        end
        function comp_refresh(k)
            if comp_showing && k <= numel(comp_line_handles)
                plotComponentsForCurve(k);
            end
        end
        % Pass live accessors for comp_showing and comp_line_handles so
        % autoFitY inside the offset widget can read component lines.
        function tf = get_comp_showing(), tf = comp_showing; end
        function ch = get_comp_handles(), ch = comp_line_handles; end
        show_offset_widget(ax1, line_handles, labels, colors, @comp_refresh, @baseY, ...
            @get_comp_showing, @get_comp_handles);
        track_child(gcf);   % the widget figure just created
    end

    function track_child(h)
        if isgraphics(h) && h ~= fig, child_figs(end+1) = h; end
    end

    function close_children()
        for c = 1:numel(child_figs)
            if isgraphics(child_figs(c)), delete(child_figs(c)); end
        end
        child_figs = gobjects(0);
    end

    function vs = get_view_state()
        % Everything the user set that should survive a refresh.
        vs.position     = fig.Position;
        vs.unit_mode    = unit_mode;
        vs.scale_n      = scale_n;
        vs.xscale       = xscale_dropdown.Value;
        vs.yscale       = yscale_dropdown.Value;
        vs.xlim         = ax1.XLim;
        vs.ylim         = ax1.YLim;
        vs.keys         = curve_keys;
        vs.visible      = active(:)';
        vs.offsets      = zeros(1, n);
        for kk = 1:n
            ud = line_handles(kk).UserData;
            if isstruct(ud) && isfield(ud,'offset'), vs.offsets(kk) = ud.offset; end
        end
        vs.comp_showing = comp_showing;
    end

    function apply_view_state(vs)
        % Restore a state from get_view_state(); curves are matched by
        % sample name, so new samples get defaults and removed ones are
        % simply absent.
        if isfield(vs,'position'), fig.Position = vs.position; end
        if isfield(vs,'unit_mode') && vs.unit_mode ~= 1
            unit_dropdown.Value = vs.unit_mode; on_unit(unit_dropdown, []);
        end
        if isfield(vs,'scale_n') && vs.scale_n ~= 0
            scale_n_edit.String = sprintf('%g', vs.scale_n); on_scale_n(scale_n_edit, []);
        end
        if isfield(vs,'xscale'), xscale_dropdown.Value = vs.xscale; on_xscale(xscale_dropdown, []); end
        if isfield(vs,'yscale'), yscale_dropdown.Value = vs.yscale; on_yscale(yscale_dropdown, []); end
        for kk = 1:n
            idx = find(strcmp(vs.keys, curve_keys{kk}), 1);
            if isempty(idx), continue; end
            if vs.offsets(idx) ~= 0
                ud = line_handles(kk).UserData; if ~isstruct(ud), ud = struct(); end
                ud.offset = vs.offsets(idx);
                line_handles(kk).UserData = ud;
                line_handles(kk).YData = line_handles(kk).YData * 10^vs.offsets(idx);
            end
        end
        if isfield(vs,'comp_showing') && vs.comp_showing && ~isempty(comp_toggle_btn)
            on_comp_toggle([], []);
        end
        for kk = 1:n
            idx = find(strcmp(vs.keys, curve_keys{kk}), 1);
            if ~isempty(idx) && ~vs.visible(idx)
                cb_handles(kk).Value = 0; on_checkbox(cb_handles(kk), []);
            end
        end
        try
            if isfield(vs,'xlim') && all(isfinite(vs.xlim)) && vs.xlim(2) > vs.xlim(1), ax1.XLim = vs.xlim; end
            if isfield(vs,'ylim') && all(isfinite(vs.ylim)) && vs.ylim(2) > vs.ylim(1), ax1.YLim = vs.ylim; end
        catch
        end
    end

    function updateCurveFromMain(j, qRaw_nm, IRaw)
        % Push updated data into browser curve j.  IRaw is already the
        % correct data to display: subtracted for single-det browsers,
        % merged for the merge browser.  No re-computation here.
        if ~isvalid(fig) || j < 1 || j > n, return; end
        % Show All Raw view: the raw curves do not change; Subtract All
        % fetches the latest processed data when the user switches back.
        if ~is_norm_view, return; end
        I_cell{j} = IRaw;
        q_cell{j} = qRaw_nm;
        qd   = q_to_x(qRaw_nm);
        newY = IRaw .* (qd .^ scale_n);
        if isvalid(line_handles(j))
            line_handles(j).XData = qd;
            % Re-apply any stored offset (e.g. from the Adjust Offsets widget)
            ud = line_handles(j).UserData;
            if ~isempty(ud) && isstruct(ud) && isfield(ud,'offset')
                line_handles(j).YData = newY * 10^ud.offset;
            else
                line_handles(j).YData = newY;
            end
        end
        % When component view is active, refresh that curve's component lines.
        if comp_showing
            plotComponentsForCurve(j);
        end
    end

% ────────────────────────────────────────────────────────────────────────
%  Scrollable list: data curves (with Edit / M buttons) + power-law overlays
% ────────────────────────────────────────────────────────────────────────

    function reposition_list()
        % Recompute every item's position from scratch (data curves,
        % then power-law rows below them) and resize/show the scrollbar
        % as needed. Called once at startup and after every PL add/remove.
        num_pl = numel(pl_overlays);
        if num_pl > 0
            total_h = n*DATA_SPACING + GAP_BEFORE_PL + num_pl*PL_SPACING;
        else
            total_h = n*DATA_SPACING;
        end
        if total_h < 1.0, total_h = 1.0; end
        scroll_panel.Position(4) = total_h;

        % Data curve rows (checkbox + Edit and/or M button)
        for k = 1:n
            item_bottom = k * DATA_SPACING;
            yTop = 1 - (item_bottom / total_h);
            hNorm = DATA_SPACING / total_h;

            % Checkbox width depends on which action buttons are shown
            % (each button is 0.20 wide, placed 0.04 after the checkbox):
            %   Edit or M only : 0.68 + 0.04 + 0.20 = 0.92
            %   Edit + M       : 0.50 + 0.04 + 0.20 + 0.02 + 0.20 = 0.96
            hasBBtn = ~isempty(bgSubInfo);
            hasMBtn = ~isempty(mergeSubInfo);
            if hasBBtn && hasMBtn,      cbWidth = 0.50;
            elseif hasBBtn || hasMBtn,  cbWidth = 0.68;
            else,                       cbWidth = 0.96;
            end

            if isgraphics(cb_handles(k))
                cb_handles(k).Position = [0.02, yTop, cbWidth, hNorm];
            else
                cb_handles(k) = uicontrol(scroll_panel,'Style','checkbox','Units','normalized', ...
                    'Position',[0.02, yTop, cbWidth, hNorm],'String',labels{k},'Value',1, ...
                    'ForegroundColor',colors(k,:),'FontSize',12,'Callback',@on_checkbox);
            end

            if hasBBtn
                bLeft = cbWidth + 0.04;
                isBackgroundRow = ~isempty(bgCurveIdx) && k == bgCurveIdx;
                if isgraphics(bg_handles(k))
                    bg_handles(k).Position = [bLeft, yTop+hNorm*0.1, 0.20, hNorm*0.8];
                else
                    bg_handles(k) = uicontrol(scroll_panel,'Style','pushbutton','Units','normalized', ...
                        'Position',[bLeft, yTop+hNorm*0.1, 0.20, hNorm*0.8], ...
                        'String','Edit','FontSize',12,'Callback',@(~,~) on_bg_edit(k));
                end
                if isBackgroundRow
                    bg_handles(k).String = 'Edit';
                    bg_handles(k).Enable = 'off';   % the background is not subtracted
                end
            end

            if hasMBtn
                mLeft = cbWidth + 0.04 + (hasBBtn * 0.22);
                if isgraphics(m_handles(k))
                    m_handles(k).Position = [mLeft, yTop+hNorm*0.1, 0.20, hNorm*0.8];
                else
                    m_handles(k) = uicontrol(scroll_panel,'Style','pushbutton','Units','normalized', ...
                        'Position',[mLeft, yTop+hNorm*0.1, 0.20, hNorm*0.8], ...
                        'String','M','FontSize',12,'Callback',@(~,~) on_merge_edit(k));
                end
            end
        end

        % Power-law rows (checkbox + text label + Edit + Delete)
        data_end = n * DATA_SPACING;
        for p = 1:num_pl
            pl_top    = data_end + GAP_BEFORE_PL + (p-1)*PL_SPACING;
            pl_bottom = pl_top + PL_SPACING;
            yTop  = 1 - (pl_bottom / total_h);
            hNorm = PL_SPACING / total_h;

            if isfield(pl_overlays(p),'cb') && isvalid(pl_overlays(p).cb)
                pl_overlays(p).cb.Position  = [0.02, yTop+hNorm*0.4, 0.08, hNorm*0.25];
                pl_overlays(p).txt.Position = [0.11, yTop, 0.50, hNorm];
                pl_overlays(p).edit_btn.Position = [0.62, yTop+hNorm*0.25, 0.17, hNorm*0.50];
                pl_overlays(p).del_btn.Position  = [0.80, yTop+hNorm*0.25, 0.16, hNorm*0.50];
            end
        end

        if total_h > 1.0
            scroll_range = total_h - 1;
            step_small = min(0.1, 0.1/max(scroll_range,0.01));
            step_large = min(0.3, 0.3/max(scroll_range,0.01));
            if isempty(scroll_bar) || ~isvalid(scroll_bar)
                scroll_bar = uicontrol(cb_panel,'Style','slider','Units','normalized', ...
                    'Position',[0.95 0 0.05 1],'Min',0,'Max',scroll_range,'Value',scroll_range, ...
                    'SliderStep',[step_small, step_large],'Callback',@on_scroll);
            else
                scroll_bar.Max = scroll_range;
                scroll_bar.SliderStep = [step_small, step_large];
                scroll_bar.Value = min(scroll_bar.Value, scroll_range);
            end
            scroll_panel.Position(2) = -scroll_bar.Value;
        else
            if ~isempty(scroll_bar) && isvalid(scroll_bar), delete(scroll_bar); end
            scroll_bar = [];
            scroll_panel.Position(2) = 0;
        end
        % Sync the Edit button colours with the master-table SF after every list rebuild.
        initBButtonStates();
    end

% ────────────────────────────────────────────────────────────────────────
%  Power-law overlay callbacks (restored from launch_curve_browser.m)
% ────────────────────────────────────────────────────────────────────────

    function on_powerlaw(~, ~)
        A0 = 1; n0 = 4;
        for k = 1:n
            if active(k)
                qd = q_to_x(q_cell{k});
                yd = get_curve_data(k);
                valid = yd > 0 & qd > 0;
                if sum(valid) >= 2
                    p = polyfit(log10(qd(valid)), log10(yd(valid)), 1);
                    n0 = -p(1); A0 = 10^p(2);
                end
                break;
            end
        end
        launch_powerlaw_widget(ax1, ax1.XLim, A0, n0, scale_n, @on_pl_added, @on_pl_removed);
        track_child(gcf);
    end

    function on_pl_added(pl_line, A_val, n_val, qdom)
        idx = numel(pl_overlays) + 1;
        color_idx = mod(idx-1, size(colors,1)) + 1;
        pl_color = colors(color_idx, :);
        set(pl_line, 'Color', pl_color);

        pl_overlays(idx).line  = pl_line;
        pl_overlays(idx).A     = A_val;
        pl_overlays(idx).n     = n_val;
        pl_overlays(idx).qdom  = qdom;
        pl_overlays(idx).color = pl_color;

        pl_name = sprintf('PL #%d\nA=%.2g, n=%.2g', idx, A_val, n_val);
        pl_overlays(idx).cb = uicontrol(scroll_panel,'Style','checkbox','Units','normalized', ...
            'Position',[0 0 0.01 0.01],'String','','Value',1, ...
            'Callback',@(src,~) set(pl_overlays(idx).line,'Visible',onoff(src.Value)));
        pl_overlays(idx).txt = uicontrol(scroll_panel,'Style','text','Units','normalized', ...
            'Position',[0 0 0.01 0.01],'String',pl_name,'ForegroundColor',pl_color,'FontSize',12, ...
            'HorizontalAlignment','left','BackgroundColor',[1 1 1]);
        pl_overlays(idx).edit_btn = uicontrol(scroll_panel,'Style','pushbutton','Units','normalized', ...
            'Position',[0 0 0.01 0.01],'String','Edit','FontSize',12,'ForegroundColor',[0 0.4 0.7], ...
            'Callback',@(~,~) edit_power_law(idx));
        pl_overlays(idx).del_btn = uicontrol(scroll_panel,'Style','pushbutton','Units','normalized', ...
            'Position',[0 0 0.01 0.01],'String','Delete','FontSize',12,'ForegroundColor',[0.7 0 0], ...
            'Callback',@(~,~) delete_power_law(idx));

        reposition_list();
    end

    function edit_power_law(idx)
        if idx > numel(pl_overlays) || isempty(pl_overlays(idx).line), return; end
        current_A = pl_overlays(idx).A;
        current_n = pl_overlays(idx).n;
        existing_line = pl_overlays(idx).line;
        existing_qdom = pl_overlays(idx).qdom;

        function on_pl_updated(~, A_val, n_val, ~)
            pl_overlays(idx).A = A_val;
            pl_overlays(idx).n = n_val;
            if isvalid(pl_overlays(idx).txt)
                pl_overlays(idx).txt.String = sprintf('PL #%d\nA=%.2g, n=%.2g', idx, A_val, n_val);
            end
        end
        function on_pl_removed_editing(~)
            delete_power_law(idx);
        end

        launch_powerlaw_widget(ax1, [min(existing_qdom) max(existing_qdom)], current_A, current_n, ...
            scale_n, @on_pl_updated, @on_pl_removed_editing, existing_line, existing_qdom);
        track_child(gcf);
    end

    function delete_power_law(idx)
        if idx < 1 || idx > numel(pl_overlays), return; end
        if isfield(pl_overlays(idx),'line') && ~isempty(pl_overlays(idx).line) && isvalid(pl_overlays(idx).line)
            delete(pl_overlays(idx).line);
        end
        for fn = {'cb','txt','edit_btn','del_btn'}
            f = fn{1};
            if isfield(pl_overlays(idx), f) && isvalid(pl_overlays(idx).(f))
                delete(pl_overlays(idx).(f));
            end
        end
        pl_overlays(idx) = [];
        % Re-index callbacks of remaining overlays (closures captured the
        % old idx) - simplest robust fix: rebuild edit/delete callbacks.
        for p = 1:numel(pl_overlays)
            pl_overlays(p).edit_btn.Callback = @(~,~) edit_power_law(p);
            pl_overlays(p).del_btn.Callback  = @(~,~) delete_power_law(p);
        end
        reposition_list();
    end

    function on_pl_removed(pl_line)
        idx = find(arrayfun(@(s) isequal(s.line, pl_line), pl_overlays));
        if ~isempty(idx), delete_power_law(idx); end
    end

    function s = onoff(v)
        if v, s = 'on'; else, s = 'off'; end
    end

% ────────────────────────────────────────────────────────────────────────
%  Edit button state helpers
% ────────────────────────────────────────────────────────────────────────

    function initBButtonStates()
        % Show each Edit button as Edit* (green, subtraction active) or Edit,
        % depending on SubtractionScalingFactor > 0 in the master table.
        if isempty(bgSubInfo) || ~isfield(bgSubInfo,'getMasterTable'), return; end
        T = bgSubInfo.getMasterTable();
        [~, subScaleCol] = detectorColumnNames(bgSubInfo.detector);
        if ~ismember(subScaleCol, T.Properties.VariableNames), return; end
        for j = 1:n
            if ~isgraphics(bg_handles(j)), continue; end
            masterRow = bgSubInfo.rowIdx(j);
            if masterRow == 1, continue; end          % background row — its Edit button is disabled
            if masterRow > height(T), continue; end
            sf = T.(subScaleCol)(masterRow);
            if sf > 0
                bg_handles(j).String          = 'Edit*';
                bg_handles(j).BackgroundColor = [0.8 1.0 0.8];
                bg_handles(j).ForegroundColor = [0   0.4  0 ];
            else
                bg_handles(j).String          = 'Edit';
                bg_handles(j).BackgroundColor = get(0,'DefaultUicontrolBackgroundColor');
                bg_handles(j).ForegroundColor = [0   0    0 ];
            end
        end
    end

% ────────────────────────────────────────────────────────────────────────
%  Edit popup: subtraction factor, binning and smoothing of one curve
% ────────────────────────────────────────────────────────────────────────

    function on_bg_edit(k)
        % Edit widget: SubtractionScalingFactor + Rebin bins + Smooth window.
        if isempty(bgSubInfo), return; end

        [I0col_b, subScaleCol_b] = detectorColumnNames(bgSubInfo.detector);
        det = bgSubInfo.detector;
        rebCol = ['BinNumber', det];      % number of points (0 = file's point count)
        lbCol  = ['Binning',   det];      % 'linear' (default) | 'log'
        swCol  = ['SmoothWindow_', det];
        masterRowIdx_b = bgSubInfo.rowIdx(k);
        T_b    = bgSubInfo.getMasterTable();
        I0_s   = T_b.(I0col_b)(masterRowIdx_b);
        I0_bg  = T_b.(I0col_b)(1);
        curSF  = T_b.(subScaleCol_b)(masterRowIdx_b);
        curNb  = 0;    if ismember(rebCol, T_b.Properties.VariableNames), curNb = T_b.(rebCol)(masterRowIdx_b); end
        curLB  = false; if ismember(lbCol, T_b.Properties.VariableNames), curLB = strcmpi(T_b.(lbCol){masterRowIdx_b}, 'log'); end
        curSW  = 0;    if ismember(swCol,  T_b.Properties.VariableNames), curSW = T_b.(swCol)(masterRowIdx_b);  end
        if I0_bg > 0 && I0_s > 0, I0_ratio_b = I0_s/I0_bg; else, I0_ratio_b = 1; end

        % ── Dialog ────────────────────────────────────────────────────
        dlg_b = figure('Name', sprintf('Edit  —  %s', labels{k}), ...
            'NumberTitle','off','MenuBar','none','ToolBar','none','Resize','off', ...
            'Position',[200 140 480 528]);
        track_child(dlg_b);

        % Subtraction section
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.90 0.92 0.07],'FontSize',12,'FontWeight','bold', ...
            'HorizontalAlignment','left','String','Background Subtraction');
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.83 0.92 0.06],'FontSize',11, ...
            'HorizontalAlignment','left','ForegroundColor',[0.4 0.4 0.4], ...
            'String','I_sub = I_s/(t*th)_s - (I0_s/I0_bg) x SF x I_bg/(t*th)_bg');
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.77 0.92 0.05],'FontSize',11,'HorizontalAlignment','left', ...
            'String',sprintf('I0(sample)=%.5g   I0(bg)=%.5g   ratio=%.4g', I0_s, I0_bg, I0_ratio_b));
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.68 0.55 0.07],'FontSize',12,'FontWeight','bold', ...
            'HorizontalAlignment','left','String','SubtractionScalingFactor:');
        sf_edit = uicontrol(dlg_b,'Style','edit','Units','normalized', ...
            'Position',[0.60 0.685 0.26 0.07],'String',sprintf('%.6g',curSF), ...
            'FontSize',12,'Callback',@b_on_sf_edit);
        eff_lbl = uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.60 0.92 0.07],'FontSize',12,'HorizontalAlignment','left', ...
            'ForegroundColor',[0 0.40 0.70], ...
            'String',sprintf('effective factor = %.4g x %.6g = %.6g', ...
                I0_ratio_b, curSF, I0_ratio_b*curSF));

        % Separator
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.575 0.92 0.005],'BackgroundColor',[0.72 0.72 0.72]);

        % Rebinning section
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.52 0.92 0.05],'FontSize',12,'FontWeight','bold', ...
            'HorizontalAlignment','left','String','Binning');
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.455 0.55 0.06],'FontSize',12,'HorizontalAlignment','left', ...
            'String','Number of points (0 = as in file):');
        nb_edit = uicontrol(dlg_b,'Style','edit','Units','normalized', ...
            'Position',[0.60 0.460 0.26 0.06],'String',sprintf('%d',round(curNb)), ...
            'FontSize',12,'Callback',@b_on_rebin_edit);
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.385 0.55 0.06],'FontSize',12,'HorizontalAlignment','left', ...
            'String','Binning:');
        lb_popup = uicontrol(dlg_b,'Style','popupmenu','Units','normalized', ...
            'Position',[0.60 0.388 0.26 0.06],'FontSize',12, ...
            'String',{'linear','log'}, ...
            'Value', 1 + double(curLB), ...
            'Callback',@b_on_rebin_edit);

        % Smoothing section
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.31 0.92 0.05],'FontSize',12,'FontWeight','bold', ...
            'HorizontalAlignment','left','String','Smoothing (moving average)');
        uicontrol(dlg_b,'Style','text','Units','normalized', ...
            'Position',[0.04 0.245 0.55 0.06],'FontSize',12,'HorizontalAlignment','left', ...
            'String','Window size (0 or 1 = off):');
        sw_edit = uicontrol(dlg_b,'Style','edit','Units','normalized', ...
            'Position',[0.60 0.250 0.26 0.06],'String',sprintf('%d',round(curSW)), ...
            'FontSize',12,'Callback',@b_on_smooth_edit);

        % Buttons  (two rows, each 0.10 tall, 5 px gap = ~0.010 normalised)
        uicontrol(dlg_b,'Style','pushbutton','Units','normalized', ...
            'Position',[0.04 0.13 0.43 0.10],'String','Apply All', ...
            'FontSize',12,'FontWeight','bold', ...
            'BackgroundColor',[0.3 0.7 0.3],'ForegroundColor',[1 1 1], ...
            'Callback',@b_on_apply);
        uicontrol(dlg_b,'Style','pushbutton','Units','normalized', ...
            'Position',[0.53 0.13 0.43 0.10],'String','Apply & Close', ...
            'FontSize',12,'FontWeight','bold', ...
            'BackgroundColor',[0.1 0.55 0.1],'ForegroundColor',[1 1 1], ...
            'Callback',@b_on_apply_close);
        uicontrol(dlg_b,'Style','pushbutton','Units','normalized', ...
            'Position',[0.04 0.02 0.43 0.10],'String','Remove BG (SF = 0)', ...
            'FontSize',12,'BackgroundColor',[0.85 0.35 0.10],'ForegroundColor',[1 1 1], ...
            'Callback',@b_on_remove);
        uicontrol(dlg_b,'Style','pushbutton','Units','normalized', ...
            'Position',[0.53 0.02 0.43 0.10],'String','Close', ...
            'FontSize',12,'Callback',@(~,~) close(dlg_b));

        % ── Callbacks ─────────────────────────────────────────────────
        function b_on_sf_edit(~,~)
            v = str2double(sf_edit.String);
            if isnan(v)||v<0, sf_edit.BackgroundColor=[1 0.8 0.8]; return; end
            sf_edit.BackgroundColor=[1 1 1];
            eff_lbl.String=sprintf('effective factor = %.4g x %.6g = %.6g',I0_ratio_b,v,I0_ratio_b*v);
            b_do_apply();
        end
        function b_on_rebin_edit(~,~), b_do_apply(); end
        function b_on_smooth_edit(~,~), b_do_apply(); end
        function b_on_apply(~,~),      b_do_apply(); end
        function b_on_apply_close(~,~)
            if b_do_apply(), close(dlg_b); end
        end
        function b_on_remove(~,~)
            sf_edit.String='0';
            eff_lbl.String='effective factor = 0  (no subtraction)';
            b_do_apply();
        end

        function ok = b_do_apply()
            ok = false;
            sf = str2double(sf_edit.String);
            nb = round(str2double(nb_edit.String));
            lb = lb_popup.Value == 2;   % 1 = linear, 2 = log
            sw = round(str2double(sw_edit.String));
            if isnan(sf)||sf<0, errordlg('SF must be >= 0.','Invalid'); return; end
            if isnan(nb)||nb<0, nb=0; nb_edit.String='0'; end
            if isnan(sw)||sw<0, sw=0; sw_edit.String='0'; end

            % Write SF and trigger subtraction + rebin + smooth. A refused
            % change (outdated browser) leaves everything as it is.
            if ~bgSubInfo.onChange(masterRowIdx_b, bgSubInfo.detector, sf), return; end
            % Write rebin/smooth params (liveSubtractSample already called by onChange,
            % but we need a separate rebin pass when only rebin/smooth changed)
            if isfield(bgSubInfo,'onRebinSmooth')
                bgSubInfo.onRebinSmooth(masterRowIdx_b, bgSubInfo.detector, nb, lb, sw);
                % Show the value actually stored (0 is replaced by the
                % file's point count).
                T_now = bgSubInfo.getMasterTable();
                if ismember(rebCol, T_now.Properties.VariableNames)
                    nb_edit.String = sprintf('%d', round(T_now.(rebCol)(masterRowIdx_b)));
                end
            end

            % Update Edit button indicator
            j_b = find(bgSubInfo.rowIdx == masterRowIdx_b, 1);
            if ~isempty(j_b) && isgraphics(bg_handles(j_b))
                if sf > 0
                    bg_handles(j_b).String          = 'Edit*';
                    bg_handles(j_b).BackgroundColor = [0.8 1.0 0.8];
                    bg_handles(j_b).ForegroundColor = [0   0.4  0];
                else
                    bg_handles(j_b).String          = 'Edit';
                    bg_handles(j_b).BackgroundColor = get(0,'DefaultUicontrolBackgroundColor');
                    bg_handles(j_b).ForegroundColor = [0 0 0];
                end
            end
            ok = true;
        end

    end  % on_bg_edit

    function on_merge_edit(k)
        if isempty(mergeSubInfo) || ~isfield(mergeSubInfo,'onChange'), return; end
        masterRow  = mergeSubInfo.rowIdx(k);
        onChange_h = mergeSubInfo.onChange;
        getTable_h = mergeSubInfo.getMasterTable;
        sType = '';
        if isfield(mergeSubInfo,'sampleType') && k<=numel(mergeSubInfo.sampleType)
            sType = mergeSubInfo.sampleType{k};
        end
        % Must match isMergeApplicable() in CurveBuilderGUI:
        %   SAXS merge (lowQ<->midQ) needs lowQ AND midQ;
        %   Full merge (SAXS<->highQ) needs highQ AND (lowQ OR midQ).
        hasSAXS = ismember(sType,{'SAXS','full'});
        hasFull  = ismember(sType,{'full','large_angle','lowQ_highQ'});
        defJpS=0.6; if isfield(mergeSubInfo,'defaultJoinSAXS'), defJpS=mergeSubInfo.defaultJoinSAXS; end
        defJpF=6.5; if isfield(mergeSubInfo,'defaultJoinFull'),  defJpF=mergeSubInfo.defaultJoinFull; end
        T = getTable_h();
        dlg = figure('Name',sprintf('M  %s',labels{k}), ...
            'NumberTitle','off','MenuBar','none','ToolBar','none','Resize','off', ...
            'Position',[230 180 430 340]);
        track_child(dlg);
        v=T.JoinPoint_SAXS(masterRow);         if v==0&&hasSAXS, v=defJpS; end
        e1=mkedit(dlg,0.83,'Join SAXS [nm^-1]:',       v,hasSAXS,'JoinPoint_SAXS',       onChange_h,getTable_h,masterRow);
        v=T.MergingScalingFactorlowQ(masterRow);
        e2=mkedit(dlg,0.67,'Scale lowQ->midQ (MF):',     v,hasSAXS,'MergingScalingFactorlowQ',onChange_h,getTable_h,masterRow);
        v=T.JoinPoint_Full(masterRow);          if v==0&&hasFull,  v=defJpF; end
        e3=mkedit(dlg,0.51,'Join Full [nm^-1]:',        v,hasFull, 'JoinPoint_Full',        onChange_h,getTable_h,masterRow);
        v=T.MergingScalingFactorhighQ(masterRow);
        e4=mkedit(dlg,0.35,'Scale highQ->SAXS (MF):',    v,hasFull, 'MergingScalingFactorhighQ',onChange_h,getTable_h,masterRow);
        uicontrol(dlg,'Style','pushbutton','Units','normalized', ...
            'Position',[0.04 0.17 0.44 0.14],'String','Apply', ...
            'FontSize',12,'FontWeight','bold', ...
            'BackgroundColor',[0.3 0.7 0.3],'ForegroundColor',[1 1 1], ...
            'Callback',@(~,~) m_apply_M(hasSAXS,hasFull,onChange_h,getTable_h,masterRow,e1,e2,e3,e4));
        uicontrol(dlg,'Style','pushbutton','Units','normalized', ...
            'Position',[0.52 0.17 0.44 0.14],'String','Default (midQ)', ...
            'FontSize',12,'BackgroundColor',[0.15 0.45 0.75],'ForegroundColor',[1 1 1], ...
            'Callback',@(~,~) m_default(hasSAXS,hasFull,onChange_h,getTable_h,masterRow,dlg));
        uicontrol(dlg,'Style','pushbutton','Units','normalized', ...
            'Position',[0.04 0.02 0.92 0.12],'String','Close','FontSize',12, ...
            'Callback',@(~,~)close(dlg));
    end

    function on_comp_toggle(~, ~)
        % Single toggle: switches between merged-curve view and component view.
        % In component mode the merged line is hidden and the individual
        % scaled sub-curves (lowQ×MFlowQ, midQ baseline, highQ×MFhighQ) are drawn
        % in the same colour.  Clicking again restores the merged lines.
        if comp_showing
            % ── Return to merged-only view ────────────────────────────
            for j = 1:numel(comp_line_handles)
                hh = comp_line_handles{j};
                for hi = 1:numel(hh)
                    if isgraphics(hh(hi)), delete(hh(hi)); end
                end
            end
            comp_line_handles = {};
            for j = 1:n
                if isvalid(line_handles(j))
                    line_handles(j).Visible = matlab.lang.OnOffSwitchState(active(j));
                end
            end
            comp_showing = false;
            if isgraphics(comp_toggle_btn)
                comp_toggle_btn.String          = 'Show Components';
                comp_toggle_btn.BackgroundColor = [0.88 0.95 1.0];
            end
        else
            % ── Switch to component view ──────────────────────────────
            comp_line_handles = cell(1, n);
            for j = 1:n
                % Hide the merged line (component circles replace it).
                if isvalid(line_handles(j))
                    line_handles(j).Visible = 'off';
                end
                plotComponentsForCurve(j);
                % plotComponentsForCurve already respects active(j) for
                % component line visibility (see end of that function).
            end
            comp_showing = true;
            if isgraphics(comp_toggle_btn)
                comp_toggle_btn.String          = 'Merged Only';
                comp_toggle_btn.BackgroundColor = [0.95 0.95 0.95];
            end
        end
    end

    function plotComponentsForCurve(j)
        % (Re-)draw the scaled component lines for browser curve j.
        if isempty(mergeSubInfo) || ~isfield(mergeSubInfo,'getComponents'), return; end
        if j <= numel(comp_line_handles)
            hh = comp_line_handles{j};
            for hi = 1:numel(hh)
                if isgraphics(hh(hi)), delete(hh(hi)); end
            end
        end
        comp_line_handles{j} = [];
        if ~active(j), return; end
        masterRow = mergeSubInfo.rowIdx(j);
        try
            comps = mergeSubInfo.getComponents(masterRow);
        catch
            return
        end
        col     = get(line_handles(j), 'Color');
        % midQ = original colour; lowQ = lighter; highQ = darker.
        col_midQ  = col;
        col_lowQ  = min(col + (1 - col) * 0.50, 1);   % 50% toward white — clearly lighter
        col_highQ = col * 0.40;                          % 60% toward black — clearly darker
        % Read the decade offset applied to the merged line (may be 0).
        offset_exp = 0;
        if ~isempty(line_handles(j).UserData) && ...
                isfield(line_handles(j).UserData, 'offset')
            offset_exp = line_handles(j).UserData.offset;
        end
        offset_fac = 10^offset_exp;
        lw   = 1.5;
        specs = {'qlowQ','IlowQ',col_lowQ; 'qmidQ','ImidQ',col_midQ; 'qhighQ','IhighQ',col_highQ};
        hs = gobjects(0);   % graphics-handle array, not double
        for fi = 1:3
            qf = specs{fi,1}; If = specs{fi,2}; c = specs{fi,3};
            if isfield(comps, qf) && isfield(comps, If)
                qd = q_to_x(comps.(qf));
                yd = comps.(If) .* (qd .^ scale_n) * offset_fac;
                ok = isfinite(qd) & isfinite(yd) & qd > 0 & yd > 0;
                if any(ok)
                    % Downsample so circles don't overlap (max ~200 markers)
                    idx = find(ok);
                    step = max(1, floor(numel(idx)/200));
                    idx = idx(1:step:end);
                    h = plot(ax1, qd(idx), yd(idx), 'o', ...
                        'Color', c, 'MarkerSize', 5, ...
                        'MarkerFaceColor', c, 'LineStyle', 'none', ...
                        'DisplayName', sprintf('%s (%s)', labels{j}, qf), ...
                        'HandleVisibility','off','HitTest','off');
                    hs(end+1) = h; %#ok<AGROW>
                end
            end
        end
        % ── Join-point tick marks ─────────────────────────────────────
        if ~isempty(mergeSubInfo)
            T_jp = mergeSubInfo.getMasterTable();
            defJpS = 0.6; if isfield(mergeSubInfo,'defaultJoinSAXS'), defJpS=mergeSubInfo.defaultJoinSAXS; end
            defJpF = 6.5; if isfield(mergeSubInfo,'defaultJoinFull'),  defJpF=mergeSubInfo.defaultJoinFull; end

            % SAXS join (lowQ ↔ midQ): tick at midQ data value — only when
            % this sample really has both detectors (no tick for midQ+highQ).
            if isfield(comps,'qmidQ') && isfield(comps,'ImidQ') && isfield(comps,'qlowQ')
                jp = T_jp.JoinPoint_SAXS(masterRow); if jp==0, jp=defJpS; end
                qdM = q_to_x(comps.qmidQ);
                ydM = comps.ImidQ .* (qdM.^scale_n) * offset_fac;
                ok2 = isfinite(qdM) & isfinite(ydM) & qdM>0 & ydM>0;
                if sum(ok2) >= 2
                    qd_jp = q_to_x(jp);
                    I_jp  = 10^interp1(log10(qdM(ok2)), log10(ydM(ok2)), log10(qd_jp), 'linear','extrap');
                    if isfinite(I_jp) && I_jp > 0
                        h = plot(ax1, [qd_jp qd_jp], [I_jp/10^0.6, I_jp*10^0.6], '--', ...
                            'Color', col, 'LineWidth', 2, 'HandleVisibility','off','HitTest','off');
                        hs(end+1) = h; %#ok<AGROW>
                    end
                end
            end

            % Full join (SAXS ↔ highQ): tick at highQ data value — only when
            % there is a SAXS part to join to (no tick for highQ-only).
            if isfield(comps,'qhighQ') && isfield(comps,'IhighQ') && ...
                    (isfield(comps,'qlowQ') || isfield(comps,'qmidQ'))
                jp = T_jp.JoinPoint_Full(masterRow); if jp==0, jp=defJpF; end
                qdH = q_to_x(comps.qhighQ);
                ydH = comps.IhighQ .* (qdH.^scale_n) * offset_fac;
                ok2 = isfinite(qdH) & isfinite(ydH) & qdH>0 & ydH>0;
                if sum(ok2) >= 2
                    qd_jp = q_to_x(jp);
                    I_jp  = 10^interp1(log10(qdH(ok2)), log10(ydH(ok2)), log10(qd_jp), 'linear','extrap');
                    if isfinite(I_jp) && I_jp > 0
                        h = plot(ax1, [qd_jp qd_jp], [I_jp/10^0.6, I_jp*10^0.6], '--', ...
                            'Color', col*0.40, 'LineWidth', 2, 'HandleVisibility','off','HitTest','off');
                        hs(end+1) = h; %#ok<AGROW>
                    end
                end
            end
        end
        comp_line_handles{j} = hs;
        % Respect the curve's active (checkbox) state: if the curve is
        % currently unchecked, keep its component lines invisible too.
        if ~active(j)
            for hi = 1:numel(hs)
                if isgraphics(hs(hi)), hs(hi).Visible = 'off'; end
            end
        end
    end

    function on_subtract_all(~, ~)
        % Refresh every curve to the latest processed result
        % (rebinned+smoothed if available, else subtracted).
        if isempty(bgSubInfo), return; end
        % Prefer per-sample processed cell arrays (rebinned/smoothed)
        if isfield(bgSubInfo,'getProcessedCells')
            try
                [qProc, IProc] = bgSubInfo.getProcessedCells();
                bgStart = 1 + double(~isempty(bgSubInfo.rowIdx) && bgSubInfo.rowIdx(1)==1);
                for j = bgStart:n
                    idx = j - bgStart + 1;
                    if idx <= numel(IProc) && ~isempty(IProc{idx})
                        I_cell{j} = IProc{idx};
                        q_cell{j} = qProc{idx};
                        qd = q_to_x(q_cell{j});
                        if isvalid(line_handles(j))
                            line_handles(j).XData = qd;
                            line_handles(j).YData = I_cell{j} .* (qd .^ scale_n) * getOffset(j);
                        end
                    end
                end
                if comp_showing, refresh_overlays(); end
                initBButtonStates();
                drawnow;
                is_norm_view = true;
                ylabel(ax1, make_ylabel(), 'FontSize', 13);
                on_reset_x(); on_reset_y();
                return;
            catch
                % fall through to matrix-based update
            end
        end
        hasRaw = isfield(bgSubInfo,'getRawMatrix');
        hasSub = isfield(bgSubInfo,'getSubMatrix');
        if ~hasRaw && ~hasSub, return; end
        rawM = []; subM = []; qRawM = [];
        if hasRaw, rawM = bgSubInfo.getRawMatrix(); end
        if hasSub, subM = bgSubInfo.getSubMatrix(); end
        if isfield(bgSubInfo,'getRawQMatrix'), qRawM = bgSubInfo.getRawQMatrix(); end
        for j = 1:n
            masterRow = bgSubInfo.rowIdx(j);
            % Full-length (un-rebinned) data needs the full-length q as well
            if ~isempty(qRawM) && masterRow <= size(qRawM,2)
                q_cell{j} = qRawM(:, masterRow);
            end
            if masterRow == 1 && ~isempty(rawM)
                I_cell{j} = rawM(:, 1);
            elseif masterRow > 1 && ~isempty(subM)
                k = masterRow - 1;
                if k <= size(subM,2)
                    I_cell{j} = subM(:, k);
                end
            end
            qd = q_to_x(q_cell{j});
            if isvalid(line_handles(j)) && numel(qd) == numel(I_cell{j})
                line_handles(j).XData = qd;
                line_handles(j).YData = I_cell{j} .* (qd .^ scale_n) * getOffset(j);
            end
        end
        initBButtonStates();
        drawnow;
        is_norm_view = true;
        ylabel(ax1, make_ylabel(), 'FontSize', 13);
    end

    function on_show_all_raw(~, ~)
        % Switch every curve to show raw (un-subtracted) detector data.
        if isempty(bgSubInfo) || ~isfield(bgSubInfo,'getRawMatrix'), return; end
        rawM = bgSubInfo.getRawMatrix();
        if isempty(rawM), return; end
        qRawM = [];
        if isfield(bgSubInfo,'getRawQMatrix'), qRawM = bgSubInfo.getRawQMatrix(); end
        for j = 1:n
            masterRow = bgSubInfo.rowIdx(j);
            if masterRow >= 1 && masterRow <= size(rawM,2)
                I_cell{j} = rawM(:, masterRow);
                % Raw data is on the original (un-rebinned) q grid
                if ~isempty(qRawM) && masterRow <= size(qRawM,2)
                    q_cell{j} = qRawM(:, masterRow);
                end
                qd = q_to_x(q_cell{j});
                if isvalid(line_handles(j)) && numel(qd) == numel(I_cell{j})
                    line_handles(j).XData = qd;
                    line_handles(j).YData = I_cell{j} .* (qd .^ scale_n) * getOffset(j);
                end
                if isgraphics(bg_handles(j)) && masterRow > 1
                    bg_handles(j).String          = 'Edit';
                    bg_handles(j).BackgroundColor = get(0,'DefaultUicontrolBackgroundColor');
                    bg_handles(j).ForegroundColor = [0 0 0];
                end
            end
        end
        drawnow;
        is_norm_view = false;
        ylabel(ax1, make_ylabel(), 'FontSize', 13);
    end

end

% ════════════════════════════════════════════════════════════════════════
%  Local functions: M popup (join points and merge factors)
% ════════════════════════════════════════════════════════════════════════

function ed = mkedit(dlg, y, lbl, val, active, col, onChange_h, getTable_h, masterRow)
% File-level helper — no workspace capture issues.
uicontrol(dlg,'Style','text','Units','normalized', ...
    'Position',[0.04 y 0.56 0.13],'String',lbl, ...
    'FontSize',12,'FontWeight','bold','HorizontalAlignment','left');
str = 'NaN'; if active, str = sprintf('%.6g',val); end
ed = uicontrol(dlg,'Style','edit','Units','normalized', ...
    'Position',[0.62 y+0.01 0.33 0.12],'FontSize',12, ...
    'String',str,'Enable',m_onoff(active),'Tag',['M_', col], ...
    'Callback',@(src,~) m_write(col,src,onChange_h,getTable_h,masterRow));
end

function m_refresh(dlg, getTable_h, masterRow)
% Show the values now in the master table in every enabled field of the M
% popup. Needed after any change: a join-point change resets its merge
% factor, and "Default" recomputes both; a stale field would otherwise be
% written back by the next Apply.
if ~isgraphics(dlg), return; end
T = getTable_h();
cols = {'JoinPoint_SAXS','MergingScalingFactorlowQ','JoinPoint_Full','MergingScalingFactorhighQ'};
fmts = {'%.4g','%.6g','%.4g','%.6g'};
for c = 1:numel(cols)
    ed = findobj(dlg, 'Tag', ['M_', cols{c}]);
    if ~isempty(ed) && strcmp(ed(1).Enable, 'on')
        ed(1).String = sprintf(fmts{c}, T.(cols{c})(masterRow));
    end
end
drawnow;
end

function m_apply_M(hasSAXS, hasFull, onChange_h, getTable_h, masterRow, e1, e2, e3, e4)
% Read ALL values first — before any onChange call can reset them.
% Only write fields the user actually changed: a join-point change resets
% its merge factor to 0 (auto-recompute), and writing back the unchanged
% old MF afterwards would silently undo that.
v1 = str2double(e1.String);
v2 = str2double(e2.String);
v3 = str2double(e3.String);
v4 = str2double(e4.String);
T0 = getTable_h();
chg = @(v, col) ~isnan(v) && abs(v - T0.(col)(masterRow)) > 1e-12*max(1,abs(v));
if hasSAXS
    if v1 >= 0 && chg(v1,'JoinPoint_SAXS'),         onChange_h(masterRow,'JoinPoint_SAXS',v1); end
    if v2 >= 0 && chg(v2,'MergingScalingFactorlowQ'), onChange_h(masterRow,'MergingScalingFactorlowQ',v2); end
end
if hasFull
    if v3 >= 0 && chg(v3,'JoinPoint_Full'),          onChange_h(masterRow,'JoinPoint_Full',v3); end
    if v4 >= 0 && chg(v4,'MergingScalingFactorhighQ'), onChange_h(masterRow,'MergingScalingFactorhighQ',v4); end
end
m_refresh(ancestor(e1,'figure'), getTable_h, masterRow);
end

function m_write(col, src, onChange_h, getTable_h, masterRow)
% Same rule as Apply: values must be >= 0 (join point 0 = default).
v = str2double(src.String);
if isnan(v) || v < 0, m_refresh(ancestor(src,'figure'), getTable_h, masterRow); return; end
onChange_h(masterRow, col, v);
m_refresh(ancestor(src,'figure'), getTable_h, masterRow);   % all fields, not only this one
end

function m_default(hasSAXS, hasFull, onChange_h, getTable_h, masterRow, dlg)
if hasSAXS
    onChange_h(masterRow,'MergingScalingFactorlowQ',0);
end
if hasFull
    onChange_h(masterRow,'MergingScalingFactorhighQ',0);
end
if nargin >= 6, m_refresh(dlg, getTable_h, masterRow); end
end

function s = m_onoff(v)
if v, s='on'; else, s='off'; end
end


% ════════════════════════════════════════════════════════════════════════
%  Local function: offset adjustment widget (separate pop-up window)
% ════════════════════════════════════════════════════════════════════════

function show_offset_widget(ax1, line_handles, labels, colors, comp_refresh_cb, baseY_cb, comp_showing_cb, comp_handles_cb)
%SHOW_OFFSET_WIDGET  Separate pop-up window with per-curve vertical
%(decade) offset controls for waterfall-style visual separation.
%Y_plotted = Y_original * 10^offset. Does not alter any underlying data
%or the master table - display only.

n_loc = numel(line_handles);

wfig = figure('Name','Adjust Curve Offsets', 'NumberTitle','off', ...
    'MenuBar','none', 'ToolBar','none', 'Position',[260 120 440 560]);

uicontrol(wfig,'Style','text','Units','normalized','Position',[0.03 0.955 0.94 0.04], ...
    'String','Y_plotted = Y_original x 10^offset', ...
    'FontSize',12,'FontWeight','bold','HorizontalAlignment','center');

rowH = min(0.84/max(n_loc,1), 0.06);
edits = gobjects(n_loc,1);

for k = 1:n_loc
    yTop = 0.90 - (k-1)*rowH;
    if ~isvalid(line_handles(k)), continue; end

    if isempty(line_handles(k).UserData) || ~isfield(line_handles(k).UserData,'offset')
        line_handles(k).UserData = struct('offset', 0);
    end
    curOffset = line_handles(k).UserData.offset;

    uicontrol(wfig,'Style','text','Units','normalized', ...
        'Position',[0.03 yTop 0.45 rowH*0.85],'String',labels{k}, ...
        'ForegroundColor',colors(k,:),'FontSize',12,'HorizontalAlignment','left');

    edits(k) = uicontrol(wfig,'Style','edit','Units','normalized', ...
        'Position',[0.50 yTop 0.18 rowH*0.85],'String',sprintf('%.2g',curOffset), ...
        'FontSize',12,'Callback',@(src,~) setOffset(k, str2double(src.String)));

    uicontrol(wfig,'Style','pushbutton','String','-','Units','normalized', ...
        'Position',[0.70 yTop 0.10 rowH*0.85],'FontSize',12, ...
        'Callback',@(~,~) stepOffset(k,-0.25));
    uicontrol(wfig,'Style','pushbutton','String','+','Units','normalized', ...
        'Position',[0.81 yTop 0.10 rowH*0.85],'FontSize',12, ...
        'Callback',@(~,~) stepOffset(k,0.25));
end

uicontrol(wfig,'Style','pushbutton','String','Reset all offsets','Units','normalized', ...
    'Position',[0.05 0.04 0.42 0.06],'FontSize',12,'Callback',@(~,~) resetAll());
uicontrol(wfig,'Style','pushbutton','String','Auto-fit Y axis','Units','normalized', ...
    'Position',[0.53 0.04 0.42 0.06],'FontSize',12,'Callback',@(~,~) autoFitY());

    function setOffset(k, v)
        if isnan(v) || ~isvalid(line_handles(k)), return; end
        line_handles(k).UserData.offset = v;
        line_handles(k).YData = baseY_cb(k) * 10^v;
        comp_refresh_cb(k);
    end

    function stepOffset(k, dv)
        if ~isvalid(line_handles(k)), return; end
        v = line_handles(k).UserData.offset + dv;
        line_handles(k).UserData.offset = v;
        line_handles(k).YData = baseY_cb(k) * 10^v;
        if isvalid(edits(k)), edits(k).String = sprintf('%.2g', v); end
        comp_refresh_cb(k);
    end

    function resetAll()
        for kk = 1:n_loc
            if ~isvalid(line_handles(kk)), continue; end
            line_handles(kk).UserData.offset = 0;
            line_handles(kk).YData = baseY_cb(kk);
            if isvalid(edits(kk)), edits(kk).String = '0'; end
            comp_refresh_cb(kk);
        end
    end

    function autoFitY()
        allY = [];
        is_comp = comp_showing_cb();
        ch_all  = comp_handles_cb();   % cell array -- must store before {} indexing
        for kk = 1:n_loc
            if ~isvalid(line_handles(kk)), continue; end
            if is_comp
                % Component view: merged lines are hidden — read component circles.
                if kk <= numel(ch_all)
                    hh = ch_all{kk};
                    for hi = 1:numel(hh)
                        if isgraphics(hh(hi)) && strcmp(hh(hi).Visible,'on')
                            yd = hh(hi).YData;
                            allY = [allY, yd(yd > 0 & isfinite(yd))]; %#ok<AGROW>
                        end
                    end
                end
            else
                if ~strcmp(line_handles(kk).Visible,'on'), continue; end
                yd = line_handles(kk).YData;
                allY = [allY, yd(yd > 0 & isfinite(yd))]; %#ok<AGROW>
            end
        end
        if ~isempty(allY)
            yl = [min(allY), max(allY)];
            ylim(ax1, yl);
        end
    end

end

% ════════════════════════════════════════════════════════════════════════
%  Local function: power-law overlay widget (restored from
%  launch_curve_browser.m, generalized to a synthetic q-domain rather
%  than one shared browser-wide q_vec).
% ════════════════════════════════════════════════════════════════════════

function launch_powerlaw_widget(ax1, qRangeForDomain, A0, n0, scale_n, add_cb, rem_cb, existing_line, existing_qdom)
    if nargin >= 9 && ~isempty(existing_qdom)
        q_dom = existing_qdom;
    else
        q_dom = logspace(log10(max(qRangeForDomain(1), 1e-6)), log10(qRangeForDomain(2)), 200);
    end

    if nargin >= 8 && ~isempty(existing_line) && isvalid(existing_line)
        pl_line = existing_line;
        y_pl = (A0 ./ q_dom.^n0) .* (q_dom.^scale_n);
        pl_line.XData = q_dom;
        pl_line.YData = y_pl;
    else
        y_pl = (A0 ./ q_dom.^n0) .* (q_dom.^scale_n);
        pl_line = plot(ax1, q_dom, y_pl, 'k--', 'LineWidth', 2, 'DisplayName', 'A/q^n', 'HitTest', 'off');
        if nargin >= 6, add_cb(pl_line, A0, n0, q_dom); end
    end

    wfig = figure('Name','Power Law', 'NumberTitle','off', 'Position',[200 200 420 260], ...
        'MenuBar','none','ToolBar','none');
    uicontrol(wfig,'Style','text','Units','normalized','Position',[0.02 0.90 0.96 0.08], ...
        'String','I = A / q^n','FontSize',12,'FontWeight','bold','HorizontalAlignment','center');

    uicontrol(wfig,'Style','text','Units','normalized','Position',[0.02 0.75 0.08 0.10], ...
        'String','A:','FontSize',12,'HorizontalAlignment','right');
    A_edit = uicontrol(wfig,'Style','edit','Units','normalized','Position',[0.11 0.76 0.22 0.10], ...
        'String',sprintf('%.4g',A0),'FontSize',12,'Callback',@on_A_edit);
    A_slider = uicontrol(wfig,'Style','slider','Units','normalized','Position',[0.35 0.78 0.61 0.08], ...
        'Min',-6,'Max',12,'Value',log10(max(A0,1e-6)),'Callback',@on_A_slider);

    uicontrol(wfig,'Style','text','Units','normalized','Position',[0.02 0.50 0.08 0.10], ...
        'String','n:','FontSize',12,'HorizontalAlignment','right');
    n_edit = uicontrol(wfig,'Style','edit','Units','normalized','Position',[0.11 0.51 0.22 0.10], ...
        'String',sprintf('%.3g',n0),'FontSize',12,'Callback',@on_n_edit);
    n_slider = uicontrol(wfig,'Style','slider','Units','normalized','Position',[0.35 0.53 0.61 0.08], ...
        'Min',-1,'Max',8,'Value',n0,'Callback',@on_n_slider);

    formula_lbl = uicontrol(wfig,'Style','text','Units','normalized','Position',[0.02 0.27 0.96 0.10], ...
        'String',sprintf('I = %.4g / q^%.3g', A0, n0),'FontSize',12,'HorizontalAlignment','center', ...
        'BackgroundColor',[0.95 0.95 0.95]);

    uicontrol(wfig,'Style','pushbutton','String','Remove','Units','normalized', ...
        'Position',[0.05 0.06 0.40 0.14],'FontSize',12,'ForegroundColor',[0.7 0 0],'Callback',@on_remove);
    uicontrol(wfig,'Style','pushbutton','String','Close','Units','normalized', ...
        'Position',[0.55 0.06 0.40 0.14],'FontSize',12,'Callback',@(~,~) close(wfig));

    A_val = A0; n_val = n0;

    function on_A_slider(src, ~)
        A_val = 10^src.Value;
        A_edit.String = sprintf('%.4g', A_val);
        update_line();
    end
    function on_A_edit(src, ~)
        v = str2double(src.String);
        if isnan(v) || v <= 0, src.BackgroundColor = [1 0.8 0.8]; return; end
        src.BackgroundColor = [1 1 1];
        A_val = v;
        A_slider.Value = max(-6, min(12, log10(v)));
        update_line();
    end
    function on_n_slider(src, ~)
        n_val = src.Value;
        n_edit.String = sprintf('%.3g', n_val);
        update_line();
    end
    function on_n_edit(src, ~)
        v = str2double(src.String);
        if isnan(v), src.BackgroundColor = [1 0.8 0.8]; return; end
        src.BackgroundColor = [1 1 1];
        n_val = v;
        n_slider.Value = max(-1, min(8, v));
        update_line();
    end
    function update_line()
        if ~isvalid(pl_line), close(wfig); return; end
        pl_line.YData = (A_val ./ q_dom.^n_val) .* (q_dom.^scale_n);
        formula_lbl.String = sprintf('I = %.4g / q^%.3g', A_val, n_val);
    end
    function on_remove(~, ~)
        if isvalid(pl_line)
            if ~isempty(rem_cb)
                rem_cb(pl_line);
            end
            delete(pl_line);
        end
        if isvalid(wfig), close(wfig); end
    end

end

% ════════════════════════════════════════════════════════════════════════
%  Local function: master-table column names of one detector, used by the
%  Edit popup. The popup edits only SubtractionScalingFactor (through
%  bgSubInfo.onChange); I0 is shown read-only. Effective factor applied
%  to the background = (I0_sample / I0_bg) x SF, or SF when I0 is 0.
% ════════════════════════════════════════════════════════════════════════

function [I0col, subScaleCol] = detectorColumnNames(detector)
    switch detector
        case 'lowQ'
            I0col = 'I0_lowQ';   subScaleCol = 'SubtractionScalingFactorlowQ';
        case 'midQ'
            I0col = 'I0_midQ'; subScaleCol = 'SubtractionScalingFactormidQ';
        case 'highQ'
            I0col = 'I0_highQ';  subScaleCol = 'SubtractionScalingFactorhighQ';
        otherwise
            error('detectorColumnNames: unknown detector "%s"', detector);
    end
end
