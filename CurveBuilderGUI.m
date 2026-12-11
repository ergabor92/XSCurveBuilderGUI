function CurveBuilderGUI
%CURVEBUILDERGUI  Integrated control panel for the transmission
%SAXS/WAXS processing pipeline, with embedded master-table editor.
%Using integrated intensity curves calculated with pyFAI
%Created by Dr. Gabor Ersek
%version 1.6
% Copyright (C) 2026 Gabor Ersek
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
%   >> CurveBuilderGUI
%   Detectors: lowQ = 3 m, midQ = 24 cm, highQ = 8 cm sample-detector distance.
%
%   The master table editor (top panel) is a live uitable that stays in
%   sync with every other part of the GUI:
%     - Editing a cell in the table writes to S.Master_table and saves
%       to disk, then invalidates the appropriate processing steps.
%     - Edit-button (subtraction, binning, smoothing) and M-button (join
%       points, merge factors) changes in the curve browsers also write to
%       S.Master_table and refresh the displayed table immediately.
%   There is therefore a SINGLE source of truth: S.Master_table.

%% ── Constants ─────────────────────────────────────────────────────────

TABLE_COLS = {'Sample_name','filename_lowQ','filename_midQ','filename_highQ', ...
    'I0_lowQ','I0_midQ','I0_highQ', ...
    'SubtractionScalingFactorlowQ','SubtractionScalingFactormidQ','SubtractionScalingFactorhighQ', ...
    'BinninglowQ','BinningmidQ','BinninghighQ', ...
    'BinNumberlowQ','BinNumbermidQ','BinNumberhighQ', ...
    'SmoothWindow_lowQ','SmoothWindow_midQ','SmoothWindow_highQ', ...
    'MergingScalingFactorlowQ','MergingScalingFactorhighQ', ...
    'JoinPoint_SAXS','JoinPoint_Full', ...
    'MeasurementTime_lowQ','MeasurementTime_midQ','MeasurementTime_highQ', ...
    'SampleThickness_lowQ','SampleThickness_midQ','SampleThickness_highQ', ...
    'AppliedCurrent_lowQ','AppliedCurrent_midQ','AppliedCurrent_highQ'};
TABLE_HDRS = {'Sample name','filename lowQ','filename midQ','filename highQ', ...
    'I0 lowQ','I0 midQ','I0 highQ', ...
    'SubtractionScalingFactor lowQ','SubtractionScalingFactor midQ','SubtractionScalingFactor highQ', ...
    'Binning lowQ','Binning midQ','Binning highQ', ...
    'BinNumber lowQ','BinNumber midQ','BinNumber highQ', ...
    'SmoothWindow lowQ','SmoothWindow midQ','SmoothWindow highQ', ...
    'MergingScalingFactor lowQ','MergingScalingFactor highQ', ...
    'JoinPoint SAXS [nm^-1]','JoinPoint Full [nm^-1]', ...
    'MeasurementTime lowQ [s]','MeasurementTime midQ [s]','MeasurementTime highQ [s]', ...
    'SampleThickness lowQ [mm]','SampleThickness midQ [mm]','SampleThickness highQ [mm]', ...
    'AppliedCurrent lowQ [mA]','AppliedCurrent midQ [mA]','AppliedCurrent highQ [mA]'};
% Column widths in pixels (long header names need the room)
TABLE_WIDTHS = {130,130,130,130, 75,75,75, 215,215,215, ...
    100,100,100, 120,120,120, 140,140,140, 195,195, 165,165, ...
    185,185,185, 190,190,190, 185,185,185};
TABLE_EDITABLE = true(1,32);

BIN_COLS   = 11:13;  % BinninglowQ/midQ/highQ: 'linear' (default) or 'log' (drop-down)
BIN_CHOICES = {'linear','log'};   % default first: pyFAI writes a linear q grid
TEXT_COLS  = [1:4, BIN_COLS];        % column indices that hold char data
NUM_COLS   = [5:10, 14:32];          % column indices that hold numeric data

% Default value of every numeric column, indexed by column number
% (NaN = text column). BinNumber 0 means "not set": step 2 replaces it by
% the number of points in the .dat file, i.e. no rebinning.
%                    I0×3     SF×3     Binning  BinNum   Smth×3   MF×2  JP×2  Time×3   Thick×3  Curr×3
DEFAULT_NUM = [NaN(1,4), 0 0 0,  1 1 1,  NaN(1,3), 0 0 0,  0 0 0,  0 0,  0 0,  1 1 1,  1 1 1,  20 20 20];

%% ── State ─────────────────────────────────────────────────────────────

cfg      = ProcessingSettingsDialog();
S        = freshState();
fileList = {'-'};    % dropdown choices for filename columns (from Data\ scan)
selectedRow = [];    % currently highlighted row in uitable

%% ── Figure ─────────────────────────────────────────────────────────────

fig = figure('Name','Transmission SAXS/WAXS Pipeline', 'NumberTitle','off', ...
    'MenuBar','none', 'ToolBar','none', 'Position',[50 20 1160 920]);

%% ── Settings bar ───────────────────────────────────────────────────────

uicontrol(fig,'Style','pushbutton','String','Settings...','Units','normalized', ...
    'Position',[0.01 0.963 0.10 0.032],'FontSize',12,'Callback',@onSettings);
dataFolderLabel = uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[0.12 0.963 0.87 0.032],'FontSize',12,'HorizontalAlignment','left', ...
    'ForegroundColor',[0.3 0.3 0.3],'String',dfText());

%% ── Master table panel (integrated editor) ─────────────────────────────

mtPanel = uipanel(fig,'Title','Master table editor','Units','normalized', ...
    'Position',[0.01 0.480 0.98 0.478],'FontSize',12,'FontWeight','bold');

% --- Toolbar row 1: file I/O + row management ----------------------------
uicontrol(mtPanel,'Style','pushbutton','String','Load .xlsx...','Units','normalized', ...
    'Position',[0.002 0.920 0.095 0.072],'FontSize',12,'Callback',@onLoadTable);
uicontrol(mtPanel,'Style','pushbutton','String','Save .xlsx...','Units','normalized', ...
    'Position',[0.099 0.920 0.095 0.072],'FontSize',12,'FontWeight','bold', ...
    'BackgroundColor',[0.85 0.93 0.85],'Callback',@onSaveTable);
uicontrol(mtPanel,'Style','pushbutton','String','New table','Units','normalized', ...
    'Position',[0.196 0.920 0.075 0.072],'FontSize',12,'Callback',@onNewTable);

% row management
uicontrol(mtPanel,'Style','pushbutton','String','Add row','Units','normalized', ...
    'Position',[0.285 0.920 0.075 0.072],'FontSize',12,'Callback',@onAddRow);
uicontrol(mtPanel,'Style','pushbutton','String','Delete','Units','normalized', ...
    'Position',[0.362 0.920 0.068 0.072],'FontSize',12,'Callback',@onDeleteRow);
uicontrol(mtPanel,'Style','pushbutton','String','Move up','Units','normalized', ...
    'Position',[0.432 0.920 0.068 0.072],'FontSize',12,'Callback',@(~,~) onMoveRow(-1));
uicontrol(mtPanel,'Style','pushbutton','String','Move down','Units','normalized', ...
    'Position',[0.502 0.920 0.068 0.072],'FontSize',12,'Callback',@(~,~) onMoveRow(+1));
uicontrol(mtPanel,'Style','pushbutton','String','Duplicate','Units','normalized', ...
    'Position',[0.572 0.920 0.075 0.072],'FontSize',12,'Callback',@onDuplicateRow);
uicontrol(mtPanel,'Style','pushbutton','String','Set as background','Units','normalized', ...
    'Position',[0.649 0.920 0.112 0.072],'FontSize',12,'Callback',@onSetBackground);

mtStatusLabel = uicontrol(mtPanel,'Style','text','Units','normalized', ...
    'Position',[0.763 0.920 0.234 0.072],'FontSize',12,'HorizontalAlignment','left', ...
    'String','No table loaded.','ForegroundColor',[0.4 0.4 0.4]);

% --- Toolbar row 2: image list refresh -----------------------------------
uicontrol(mtPanel,'Style','pushbutton','String','Refresh image list','Units','normalized', ...
    'Position',[0.002 0.845 0.150 0.065],'FontSize',12,'Callback',@onRefreshFiles);
scanStatusLabel = uicontrol(mtPanel,'Style','text','Units','normalized', ...
    'Position',[0.158 0.845 0.839 0.065],'FontSize',12,'HorizontalAlignment','left', ...
    'String','','ForegroundColor',[0.4 0.4 0.4]);

% --- uitable -------------------------------------------------------------
tbl = uitable(mtPanel,'Units','normalized','Position',[0 0 1.0 0.835], ...
    'ColumnName',TABLE_HDRS,'ColumnWidth',TABLE_WIDTHS,'ColumnEditable',TABLE_EDITABLE, ...
    'FontSize',12,'CellSelectionCallback',@onTableCellSelect, ...
    'CellEditCallback',@onTableCellEdit);
updateColumnFormat();

%% ── Action panel ────────────────────────────────────────────────────────

actionPanel = uipanel(fig,'Title','','Units','normalized', ...
    'Position',[0.01 0.340 0.98 0.120],'FontSize',12);

processBtn = uicontrol(actionPanel,'Style','pushbutton','String','Process Data', ...
    'Units','normalized','Position',[0.005 0.08 0.17 0.84],'FontSize',12,'FontWeight','bold', ...
    'BackgroundColor',[0.75 0.93 0.75],'Enable','off','Callback',@onProcessData);
processStatus = uicontrol(actionPanel,'Style','text','Units','normalized', ...
    'Position',[0.18 0.08 0.29 0.84],'FontSize',12,'HorizontalAlignment','left', ...
    'String','Load or create a master table.','ForegroundColor',[0.45 0.45 0.45]);
saveBtn = uicontrol(actionPanel,'Style','pushbutton','String','Save / Export...', ...
    'Units','normalized','Position',[0.48 0.08 0.16 0.84],'FontSize',12,'FontWeight','bold', ...
    'BackgroundColor',[0.75 0.88 0.95],'Enable','off','Callback',@onSaveExport);
plotSingleBtn = uicontrol(actionPanel,'Style','pushbutton','String','Plot Single...', ...
    'Units','normalized','Position',[0.65 0.08 0.16 0.84],'FontSize',12, ...
    'Enable','off','Callback',@onPlotSingleDetector);
plotMergedBtn = uicontrol(actionPanel,'Style','pushbutton','String','Plot Merged...', ...
    'Units','normalized','Position',[0.82 0.08 0.17 0.84],'FontSize',12, ...
    'Enable','off','Callback',@onPlotMerged);

%% ── Log panel ───────────────────────────────────────────────────────────

uicontrol(fig,'Style','text','Units','normalized','Position',[0.01 0.316 0.09 0.022], ...
    'String','Log:','FontSize',12,'HorizontalAlignment','left','FontWeight','bold');
logBox = uicontrol(fig,'Style','listbox','Units','normalized', ...
    'Position',[0.01 0.005 0.98 0.305],'FontSize',12,'String',{},'Max',2,'Min',0);

%% ── Auto-load master table if Settings already set ──────────────────────

if ~isempty(cfg.masterTableFile) && exist(cfg.masterTableFile,'file')
    loadMasterTableFromDisk();
    logMsg('Pipeline ready.');
else
    logMsg('Pipeline ready. Load a master table or create one using the editor above.');
end

%% ════════════════════════════════════════════════════════════════════════
%%  Callbacks
%% ════════════════════════════════════════════════════════════════════════

    function onSettings(~, ~)
        oldPath   = cfg.masterTableFile;
        oldDataF  = cfg.DataFolder;
        oldJpSAXS = cfg.pointOfJoining_SAXS;
        oldJpFull = cfg.pointOfJoining_Full;
        dataFlds  = {'DataFolder','iqSubfolder','imgSubfolder','nHeaderLines','imgExt','halfbox'};
        oldData   = cellfun(@(f) cfg.(f), dataFlds, 'UniformOutput', false);
        cfg = ProcessingSettingsDialog(cfg);
        dataFolderLabel.String = dfText();
        if ~strcmp(oldDataF, cfg.DataFolder)
            onRefreshFiles();
        end
        pathChanged = ~strcmp(oldPath, cfg.masterTableFile);
        if ~isempty(cfg.masterTableFile) && exist(cfg.masterTableFile,'file') && (pathChanged || S.nSamples == 0)
            loadMasterTableFromDisk();
        end
        % Settings that change which data are read (folders, header lines,
        % image extension, I0 box): processed data no longer match.
        newData = cellfun(@(f) cfg.(f), dataFlds, 'UniformOutput', false);
        if ~isequal(oldData, newData) && canLiveSubtract()
            invalidateFromStep(1);
            markDataStale();
            logMsg('Data settings changed - click Process Data to re-read the files.');
        end
        % Propagate changed join-point defaults to any rows that still
        % hold the previous global value (i.e. the user hasn't overridden
        % them per-sample).  Rows already set to a different value are
        % left untouched.
        if S.nSamples > 0
            jpSAXS_changed = cfg.pointOfJoining_SAXS ~= oldJpSAXS;
            jpFull_changed  = cfg.pointOfJoining_Full  ~= oldJpFull;
            % As for a join point edited in the table, the matching merge
            % factor is reset to 0 (auto) and the merged curves are rebuilt.
            changedRows = false(S.nSamples, 1);
            if jpSAXS_changed
                mask = S.Master_table.JoinPoint_SAXS == oldJpSAXS;
                S.Master_table.JoinPoint_SAXS(mask) = cfg.pointOfJoining_SAXS;
                S.Master_table.MergingScalingFactorlowQ(mask) = 0;
                changedRows = changedRows | mask;
            end
            if jpFull_changed
                mask = S.Master_table.JoinPoint_Full == oldJpFull;
                S.Master_table.JoinPoint_Full(mask) = cfg.pointOfJoining_Full;
                S.Master_table.MergingScalingFactorhighQ(mask) = 0;
                changedRows = changedRows | mask;
            end
            if jpSAXS_changed || jpFull_changed
                if canLiveMerge() && ~S.rawStale
                    for k = find(changedRows(2:end))'
                        rebuildMergedForSample(k);
                        pushToMergedBrowser(k);
                    end
                    invalidateFromStep(6);
                elseif canLiveSubtract()
                    invalidateFromStep(5);
                end
                refreshTableDisplay();
                saveTableToDisk();
                logMsg(sprintf(['Join-point defaults updated: SAXS=%.4g, Full=%.4g nm^-1 (%d row(s) ' ...
                    'that used the old default follow; their merge factors are recomputed).'], ...
                    cfg.pointOfJoining_SAXS, cfg.pointOfJoining_Full, sum(changedRows)));
            end
        end
        logMsg('Settings updated.');
    end

    function loadMasterTableFromDisk()
        try
            T = readtable(cfg.masterTableFile, 'TextType', 'char');
        catch ME
            logMsg(['ERROR loading master table: ', ME.message]); return;
        end
        T = migrateDetectorNames(T);  % 3m/24cm/8cm -> lowQ/midQ/highQ in column names
        T = migrateOldBinColumns(T);  % NbinsRebin_*/LogBins_* -> BinNumber*/Binning*
        T = ensureAllColumns(T);    % add any columns missing from old files
        T = coerceColumnTypes(T);   % fix type mismatches readtable can introduce
        % Standard column order first (migrated columns are appended at the
        % end by migrateOldBinColumns), any extra user columns after them.
        vn = T.Properties.VariableNames;
        T = T(:, [TABLE_COLS, setdiff(vn, TABLE_COLS, 'stable')]);
        applyTable(T);
        logMsg(sprintf('Loaded: %s  (%d rows)', shortenPath(cfg.masterTableFile), S.nSamples));
    end

    function T = coerceColumnTypes(T)
        % readtable from xlsx sometimes returns numeric columns as char/cell
        % (e.g. when blank cells appear in the spreadsheet). Convert them.
        for ci = NUM_COLS
            cn = TABLE_COLS{ci};
            if ~ismember(cn, T.Properties.VariableNames), continue; end
            col = T.(cn);
            if ~isnumeric(col)
                % cell / char / string / logical -> double; unreadable or
                % empty entries become NaN and get the column default below
                T.(cn) = toNumCol(col);
            end
            % Replace any remaining NaN from failed conversions with the column default
            colNow = T.(cn);
            defVal = DEFAULT_NUM(ci);
            colNow(isnan(colNow)) = defVal;
            if startsWith(cn, 'BinNumber')
                colNow = max(0, round(colNow));   % whole number of points, >= 0
            end
            T.(cn) = colNow;
        end
        % Ensure text columns are cell arrays of char (not string arrays)
        for ci = TEXT_COLS
            cn = TABLE_COLS{ci};
            if ~ismember(cn, T.Properties.VariableNames), continue; end
            col = T.(cn);
            if isstring(col) || ischar(col)
                T.(cn) = cellstr(col);
            elseif ~iscell(col)
                T.(cn) = arrayfun(@(x) char(string(x)), col, 'UniformOutput', false);
            end
            if ismember(ci, BIN_COLS)
                T.(cn) = cellfun(@normBinning, T.(cn), 'UniformOutput', false);
            end
        end
    end

    function b = normBinning(x)
        % 'log' for anything starting with "log" (or a nonzero number, as in
        % the old LogBins column); 'linear' otherwise, including empty cells.
        % Linear is the default because pyFAI writes a linear q grid.
        if isnumeric(x) || islogical(x)
            if ~isempty(x) && ~isnan(x) && x ~= 0, b = 'log'; else, b = 'linear'; end
            return
        end
        txt = lower(strtrim(char(string(x))));
        num = str2double(txt);                      % e.g. "1" typed in Excel
        if startsWith(txt, 'log') || (~isnan(num) && num ~= 0)
            b = 'log';
        else
            b = 'linear';
        end
    end

    function T = migrateDetectorNames(T)
        % Older tables name the detectors by distance (filename_3m,
        % I0_24cm, MergingScalingFactor8cm, ...). Rename those columns to
        % lowQ (3 m), midQ (24 cm) and highQ (8 cm). A column whose new
        % name already exists is left alone.
        vn = T.Properties.VariableNames;
        nRen = 0;
        for c = 1:numel(vn)
            nn = regexprep(vn{c}, '(?<![0-9])24cm', 'midQ');
            nn = regexprep(nn,    '(?<![0-9])8cm',  'highQ');
            nn = regexprep(nn,    '(?<![0-9])3m(?!m)', 'lowQ');
            if ~strcmp(nn, vn{c}) && ~ismember(nn, T.Properties.VariableNames)
                T.Properties.VariableNames{strcmp(T.Properties.VariableNames, vn{c})} = nn;
                nRen = nRen + 1;
            end
        end
        if nRen > 0
            logMsg(sprintf(['Old table format: renamed %d column(s) from 3m/24cm/8cm to ', ...
                'lowQ/midQ/highQ.'], nRen));
        end
    end

    function T = migrateOldBinColumns(T)
        % Tables from earlier versions have NbinsRebin_* (0 = off) and
        % LogBins_* (1/0). Convert them to BinNumber* / Binning* and drop
        % the old columns. NbinsRebin = 0 becomes BinNumber = 0, which is
        % filled with the file's point count on the next Process Data.
        % Binning becomes 'log' only where the old table actually rebinned
        % with log bins (NbinsRebin > 0 and LogBins = 1); every other row
        % gets the new default 'linear'.
        vn = T.Properties.VariableNames;
        dets = {'lowQ','midQ','highQ'};
        converted = {};
        for d = 1:3
            oldN = ['NbinsRebin_', dets{d}];  newN = ['BinNumber', dets{d}];
            oldL = ['LogBins_',    dets{d}];  newL = ['Binning',   dets{d}];
            nbOld = zeros(height(T), 1);
            if ismember(oldN, vn)
                nbOld = toNumCol(T.(oldN));
                nbOld(isnan(nbOld) | nbOld < 0) = 0;
                nbOld = round(nbOld);
                if ~ismember(newN, vn), T.(newN) = nbOld; end
                T.(oldN) = [];
                converted{end+1} = oldN; %#ok<AGROW>
            end
            if ismember(oldL, vn)
                if ~ismember(newL, vn)
                    v = toNumCol(T.(oldL));
                    b = repmat({'linear'}, height(T), 1);
                    b(~isnan(v) & v ~= 0 & nbOld > 0) = {'log'};
                    T.(newL) = b;
                end
                T.(oldL) = [];
                converted{end+1} = oldL; %#ok<AGROW>
            end
        end
        if ~isempty(converted)
            logMsg(['Old table format: converted ', strjoin(converted, ', '), ...
                ' to BinNumber*/Binning*. BinNumber = 0 is set to the file''s point count on Process Data.']);
        end
    end

    function v = toNumCol(col)
        % Any table column (numeric, logical, cell of char/numbers, string)
        % -> double column vector; unreadable entries become NaN.
        if isnumeric(col) || islogical(col)
            v = double(col(:));
        elseif iscell(col)
            v = NaN(numel(col), 1);
            for ii = 1:numel(col)
                x = col{ii};
                if (isnumeric(x) || islogical(x)) && isscalar(x)
                    v(ii) = double(x);
                elseif ischar(x) || (isstring(x) && isscalar(x))
                    v(ii) = str2double(x);
                end
            end
        else
            v = str2double(string(col(:)));
        end
    end

    function applyTable(T, perm)
        % Single entry point for changing S.Master_table from any source.
        % perm (optional) describes a row operation on the current table:
        % new row r was old row perm(r) (0 = new empty row). With it, the
        % processed data are re-ordered with the rows and subtraction /
        % merging are recomputed from the raw curves, and open browsers are
        % refreshed. Without it (load / new table) processed data are
        % discarded and open browsers are marked outdated.
        if nargin < 2, perm = []; end
        % Processed data are kept only when they still match the table's
        % files (no filename / data-setting change since Process Data).
        keepData = ~isempty(perm) && canLiveSubtract() && isfield(S,'sampleType') && ~S.rawStale;
        S.Master_table = T;
        S.nSamples = height(T);
        S.nCurves  = max(0, S.nSamples - 1);
        if ~isempty(selectedRow) && selectedRow > S.nSamples, selectedRow = []; end
        % Fill any rows that still have 0 in the join-point columns with
        % the current global cfg defaults so they are visible in the table.
        if ismember('JoinPoint_SAXS', S.Master_table.Properties.VariableNames)
            mask = S.Master_table.JoinPoint_SAXS == 0;
            S.Master_table.JoinPoint_SAXS(mask) = cfg.pointOfJoining_SAXS;
        end
        if ismember('JoinPoint_Full', S.Master_table.Properties.VariableNames)
            mask = S.Master_table.JoinPoint_Full == 0;
            S.Master_table.JoinPoint_Full(mask) = cfg.pointOfJoining_Full;
        end
        refreshTableDisplay();
        mtStatusLabel.String = sprintf('%s  (%d rows)', shortenPath(cfg.masterTableFile), S.nSamples);
        processBtn.Enable = 'on';

        if keepData
            try
                reindexProcessedData(perm);
                S.quietLog = true;
                step4_subtractBackground();
                step4b_rebinSmooth();
                step5_buildMerged();
                S.quietLog = false;
                logMsg('Rows changed: processed data re-ordered, subtraction and merging recomputed.');
                refreshOpenBrowsers();
                return
            catch ME
                S.quietLog = false;
                logMsg(['WARNING: could not recompute after the row change (', ME.message, ...
                    ') - click Process Data.']);
            end
        end

        % Processed arrays are indexed by table row and cannot be mapped to
        % this table: discard them.
        clearProcessedData();
        S.rawStale = false;
        S.haslowQ = false; S.hasmidQ = false; S.hashighQ = false;
        S.activelowQ = []; S.activemidQ = []; S.activehighQ = [];   % "unknown" until step 1
        markBrowsersOutdated();
        S.dataProcessed = false;
        saveBtn.Enable = 'off';
        plotSingleBtn.Enable = 'off';
        plotMergedBtn.Enable  = 'off';
        processStatus.String = 'Click Process Data to compute curves.';
        processStatus.ForegroundColor = [0.45 0.45 0.45];
    end

    function reindexProcessedData(perm)
        % Re-order the raw per-row arrays and activity flags after a row
        % operation (see applyTable). Derived arrays (subtracted, rebinned,
        % merged) are rebuilt afterwards by steps 4, 4b and 5.
        m = perm(:)' > 0; src = perm(m);
        nNew = numel(perm);
        for dd = {'lowQ','midQ','highQ'}
            d = dd{1};
            aOld = S.(['active', d]);
            aNew = false(nNew, 1);
            if ~isempty(aOld), aNew(m) = aOld(src); end
            S.(['active', d]) = aNew;
            hasRaw = isfield(S, ['Int', d]);
            S.(['has', d]) = any(aNew) && hasRaw;
            if S.(['has', d])
                for f = {'q','Int','dInt'}
                    fld = [f{1}, d];
                    M = S.(fld); Mn = NaN(size(M,1), nNew);
                    Mn(:, m) = M(:, src);
                    S.(fld) = Mn;
                end
            else
                % Detector no longer used by any row: drop its arrays.
                flds = {['q' d], ['Int' d], ['dInt' d], ['Int' d 'Sub'], ['dInt' d 'Sub'], ...
                        ['q' d 'RebCell'], ['Int' d 'RebCell'], ['dInt' d 'RebCell'], ['qUnit' d]};
                S = rmfield(S, flds(isfield(S, flds)));
            end
        end
    end

    function T = ensureAllColumns(T)
        % Add any missing columns with sensible defaults.
        for ci = 1:numel(TABLE_COLS)
            cn = TABLE_COLS{ci};
            if ~ismember(cn, T.Properties.VariableNames)
                if ismember(ci, TEXT_COLS)
                    if ci == 1
                        T.(cn) = arrayfun(@(r) sprintf('Sample%d',r), (1:height(T))', 'UniformOutput',false);
                    elseif ismember(ci, BIN_COLS)
                        T.(cn) = repmat({'linear'}, height(T), 1);
                    else
                        T.(cn) = repmat({'-'}, height(T), 1);
                    end
                elseif strcmp(cn, 'JoinPoint_SAXS')
                    % Default to the global cfg value so the user sees the
                    % effective joining point rather than a confusing 0.
                    T.(cn) = repmat(cfg.pointOfJoining_SAXS, height(T), 1);
                elseif strcmp(cn, 'JoinPoint_Full')
                    T.(cn) = repmat(cfg.pointOfJoining_Full, height(T), 1);
                else
                    T.(cn) = repmat(DEFAULT_NUM(ci), height(T), 1);
                end
            end
        end
    end

    % ── uitable <-> S.Master_table sync ───────────────────────────────

    function refreshTableDisplay()
        if S.nSamples == 0, tbl.Data = {}; return; end
        n = S.nSamples;
        data = cell(n, numel(TABLE_COLS));
        for ci = 1:numel(TABLE_COLS)
            cn = TABLE_COLS{ci};
            if ~ismember(cn, S.Master_table.Properties.VariableNames), continue; end
            col = S.Master_table.(cn);
            for ri = 1:n
                if ismember(ci, TEXT_COLS)
                    if iscell(col), data{ri,ci} = col{ri};
                    else, data{ri,ci} = char(string(col(ri)));
                    end
                else
                    data{ri,ci} = col(ri);
                end
            end
        end
        tbl.Data = data;
        updateColumnFormat();
    end

    function updateColumnFormat()
        cf = repmat({'char'}, 1, numel(TABLE_COLS));
        for ci = 2:4, cf{ci} = fileList; end
        for ci = BIN_COLS, cf{ci} = BIN_CHOICES; end
        for ci = NUM_COLS, cf{ci} = 'numeric'; end
        tbl.ColumnFormat = cf;
    end

    function onTableCellSelect(~, event)
        if ~isempty(event.Indices)
            selectedRow = event.Indices(1,1);
        end
    end

    function onTableCellEdit(~, event)
        if isempty(event.Indices) || S.nSamples == 0, return; end
        r  = event.Indices(1);
        ci = event.Indices(2);
        cn = TABLE_COLS{ci};
        newVal = event.NewData;

        % --- Guard: reject edits on merge/join-point cells that are not
        %     applicable for this row (wrong detector combination).
        %     Revert to the previous value so the table stays consistent.
        % MergingScalingFactor = cols 20-21, JoinPoint = cols 22-23 in new layout
        if ismember(ci, [20 21 22 23]) && ~isMergeApplicable(r, ci)
            tbl.Data{r,ci} = event.PreviousData;
            logMsg(sprintf('Row %d (%s): %s cannot be edited - detectors required for this merge are not active.', ...
                r, S.Master_table.Sample_name{r}, cn));
            return
        end

        % Write to S.Master_table
        if ismember(ci, BIN_COLS)
            newVal = normBinning(newVal);
            S.Master_table.(cn){r} = newVal;
        elseif ismember(ci, TEXT_COLS)
            if isempty(newVal) || (ischar(newVal) && isempty(strtrim(newVal)))
                newVal = '-';
            end
            S.Master_table.(cn){r} = newVal;
        else
            if ischar(newVal) || isstring(newVal), newVal = str2double(newVal); end
            if isempty(newVal) || isnan(newVal), refreshTableDisplay(); return; end
            if any(strcmp(cn, {'JoinPoint_SAXS','JoinPoint_Full'})) && newVal == 0
                % 0 = "use the default": show the effective value, as on load
                newVal = iif(strcmp(cn,'JoinPoint_SAXS'), cfg.pointOfJoining_SAXS, cfg.pointOfJoining_Full);
            end
            if contains(cn,'BinNumber')
                % Whole number >= 0; 0 = "use the file's point count".
                newVal = max(0, round(newVal));
                det = strrep(cn, 'BinNumber', '');
                if newVal == 0
                    npts = filePointCount(r, det);
                    if npts > 0, newVal = npts; end   % else stays 0 until Process Data
                end
                S.Master_table.(cn)(r) = newVal;
                refreshTableDisplay();
            else
                S.Master_table.(cn)(r) = newVal;
            end
        end

        saveTableToDisk();

        % Live recompute + browser push, then step invalidation
        if ismember(ci, 2:4)          % filename changed
            invalidateFromStep(1);
            markDataStale();
        elseif ismember(ci, 5:7) || contains(cn,'SubtractionScalingFactor') || ...
               contains(cn,'MeasurementTime') || contains(cn,'SampleThickness')
            % Anything that enters the subtraction. A change on row 1 (the
            % background) affects every sample, so recompute all of them.
            if contains(cn,'lowQ'), det = 'lowQ'; elseif contains(cn,'midQ'), det = 'midQ'; else, det = 'highQ'; end
            if r == 1, ks = 1:S.nCurves; else, ks = r - 1; end
            for k = ks
                liveRecomputeSample(k);
                pushToSingleDetBrowser(k, det);
                pushToMergedBrowser(k);
            end
            if canLiveMerge(), invalidateFromStep(6); else, invalidateFromStep(4); end
            logMsg(sprintf('Row %d: %s = %.6g', r, cn, newVal));
        elseif contains(cn,'BinNumber') || contains(cn,'SmoothWindow') || contains(cn,'Binning')
            if contains(cn,'lowQ'), det = 'lowQ'; elseif contains(cn,'midQ'), det = 'midQ'; else, det = 'highQ'; end
            if r == 1
                logMsg('Row 1 is the background - it is not rebinned/smoothed, value stored only.');
                return
            end
            k = r - 1;
            if canLiveSubtract()
                rebinSmoothSample(k, det);
                pushToSingleDetBrowser(k, det);
                if canLiveMerge()
                    rebuildMergedForSample(k);
                    pushToMergedBrowser(k);
                    invalidateFromStep(6);
                else
                    invalidateFromStep(5);
                end
            end
            if ischar(newVal)
                logMsg(sprintf('Row %d: %s = %s', r, cn, newVal));
            else
                logMsg(sprintf('Row %d: %s = %g', r, cn, newVal));
            end
        elseif contains(cn,'MergingScalingFactor')
            k = r - 1;
            if canLiveMerge()
                rebuildMergedForSample(k);
                pushToMergedBrowser(k);
                refreshTableDisplay(); saveTableToDisk();   % show auto-computed MF when 0 was entered
                invalidateFromStep(6);
            else
                invalidateFromStep(5);
            end
            logMsg(sprintf('Row %d: %s = %.6g', r, cn, newVal));
        elseif strcmp(cn,'JoinPoint_SAXS') || strcmp(cn,'JoinPoint_Full')
            k = r - 1;
            % Same behaviour as the M dialog: a new join point resets the
            % matching merge factor so it is auto-recomputed at the new q.
            if strcmp(cn,'JoinPoint_SAXS')
                S.Master_table.MergingScalingFactorlowQ(r) = 0;
            else
                S.Master_table.MergingScalingFactorhighQ(r) = 0;
            end
            if canLiveMerge()
                rebuildMergedForSample(k);
                pushToMergedBrowser(k);
                invalidateFromStep(6);
            else
                invalidateFromStep(5);
            end
            refreshTableDisplay(); saveTableToDisk();
            logMsg(sprintf('Row %d: %s = %.4g nm^-1 (matching merge factor reset to 0 = auto)', r, cn, newVal));
        end
    end

    function ok = isMergeApplicable(r, ci)
        % Returns false when we know a merge-related cell (cols 20-23)
        % is not meaningful for row r, so the edit should be rejected.
        % Before step 1, activity is unknown → allow all edits.
        if ~isfield(S,'activelowQ') || isempty(S.activelowQ) || numel(S.activelowQ) < r
            ok = true; return;
        end
        % Row 1 is the background — it is never merged
        if r == 1
            ok = false; return;
        end
        slowQ   = S.haslowQ   && S.activelowQ(r)   && S.activelowQ(1);
        smidQ = S.hasmidQ && S.activemidQ(r) && S.activemidQ(1);
        shighQ  = S.hashighQ  && S.activehighQ(r)  && S.activehighQ(1);
        switch ci
            case {20, 22}   % MergingScalingFactorlowQ  /  JoinPoint_SAXS
                ok = slowQ && smidQ;
            case {21, 23}   % MergingScalingFactorhighQ  /  JoinPoint_Full
                ok = shighQ && (slowQ || smidQ);
            otherwise
                ok = true;
        end
    end

    function saveTableToDisk()
        if isempty(cfg.masterTableFile), return; end
        try
            writetable(S.Master_table, cfg.masterTableFile);
        catch ME
            logMsg(['WARNING: could not save table to disk: ', ME.message]);
        end
    end

    % ── File scanning for filename dropdowns ───────────────────────────

    function onRefreshFiles(~, ~)
        if ~isfield(cfg,'imgSubfolder'), cfg.imgSubfolder = 'Images'; end
        if ~isfield(cfg,'iqSubfolder'),  cfg.iqSubfolder  = 'Iq';    end
        ext     = cfg.imgExt;
        imgDir  = fullfile(cfg.DataFolder, cfg.imgSubfolder);
        iqDir   = fullfile(cfg.DataFolder, cfg.iqSubfolder);
        if ~exist(imgDir,'dir')
            scanStatusLabel.String = sprintf('"%s" subfolder not found in %s.', cfg.imgSubfolder, cfg.DataFolder);
            scanStatusLabel.ForegroundColor = [0.7 0 0];
            return
        end
        d     = dir(fullfile(imgDir, ['*', ext]));
        names = sort(erase({d.name}, ext));
        fileList = [{'-'}, names];
        updateColumnFormat();
        % Cross-check against Iq/ subfolder
        if ~exist(iqDir,'dir')
            scanStatusLabel.String = sprintf('%d image(s) found. WARNING: "%s" subfolder missing.', numel(names), cfg.iqSubfolder);
            scanStatusLabel.ForegroundColor = [0.7 0.4 0];
        else
            dIq    = dir(fullfile(iqDir,'*.dat'));
            iqNames = erase({dIq.name},'.dat');
            imgOnly = setdiff(names,  iqNames);
            iqOnly  = setdiff(iqNames, names);
            if isempty(imgOnly) && isempty(iqOnly)
                scanStatusLabel.String = sprintf('%d image(s); all match .dat files in %s\\.', numel(names), cfg.iqSubfolder);
                scanStatusLabel.ForegroundColor = [0 0.5 0];
            else
                msg = sprintf('%d image(s). %d image(s) without .dat', numel(names), numel(imgOnly));
                if ~isempty(iqOnly), msg = sprintf('%s; %d .dat(s) without image', msg, numel(iqOnly)); end
                if numel(imgOnly) <= 3 && ~isempty(imgOnly)
                    msg = sprintf('%s  [%s]', msg, strjoin(imgOnly,', ')); end
                scanStatusLabel.String = [msg, '.'];
                scanStatusLabel.ForegroundColor = [0.7 0.4 0];
                if ~isempty(imgOnly), logMsg(sprintf('Mismatch: %d image(s) have no .dat in %s', numel(imgOnly), cfg.iqSubfolder)); end
                if ~isempty(iqOnly),  logMsg(sprintf('Mismatch: %d .dat(s) have no image in %s', numel(iqOnly), cfg.imgSubfolder)); end
            end
        end
    end

    % ── Row management ────────────────────────────────────────────────

    function onNewTable(~, ~)
        T = makeEmptyTable(1);
        T.Sample_name{1} = 'Background';
        cfg.masterTableFile = '';
        applyTable(T);
        mtStatusLabel.String = '(unsaved new table)';
    end

    function onLoadTable(~, ~)
        startDir = cfg.DataFolder;
        if isempty(startDir), startDir = pwd; end
        [file, path] = uigetfile({'*.xlsx','Excel Files (*.xlsx)'},'Load master table', startDir);
        if isequal(file, 0), return; end
        cfg.masterTableFile = fullfile(path, file);
        loadMasterTableFromDisk();
    end

    function onSaveTable(~, ~)
        if S.nSamples == 0, logMsg('Nothing to save.'); return; end
        startPath = cfg.masterTableFile;
        if isempty(startPath), startPath = 'Master_table.xlsx'; end
        [file, path] = uiputfile('*.xlsx','Save master table as', startPath);
        if isequal(file, 0), return; end
        cfg.masterTableFile = fullfile(path, file);
        saveTableToDisk();
        mtStatusLabel.String = sprintf('%s  (%d rows)', shortenPath(cfg.masterTableFile), S.nSamples);
        logMsg(sprintf('Saved to %s', cfg.masterTableFile));
    end

    function T = makeEmptyTable(nRows)
        T = cell2table(cell(nRows, numel(TABLE_COLS)), 'VariableNames', TABLE_COLS);
        for ci = TEXT_COLS
            if ci == 1
                for r = 1:nRows, T.(TABLE_COLS{ci}){r} = sprintf('Sample%d', r); end
            elseif ismember(ci, BIN_COLS)
                for r = 1:nRows, T.(TABLE_COLS{ci}){r} = 'linear'; end
            else
                for r = 1:nRows, T.(TABLE_COLS{ci}){r} = '-'; end
            end
        end
        for ci = NUM_COLS
            T.(TABLE_COLS{ci}) = repmat(DEFAULT_NUM(ci), nRows, 1);
        end
        % Join points default to the current global cfg values so the user
        % can see the effective value immediately (0 still means "use global").
        T.JoinPoint_SAXS(:) = cfg.pointOfJoining_SAXS;
        T.JoinPoint_Full(:)  = cfg.pointOfJoining_Full;
    end

    function newRow = defaultRow(name)
        newRow = makeEmptyTable(1);   % already fills JoinPoint_* from cfg
        newRow.Sample_name{1} = name;
        newRow.SubtractionScalingFactorlowQ(1)  = 1;
        newRow.SubtractionScalingFactormidQ(1) = 1;
        newRow.SubtractionScalingFactorhighQ(1)  = 1;
    end

    function onAddRow(~, ~)
        nR = sprintf('Sample%d', max(0, S.nSamples - 1) + 1);
        if S.nSamples == 0
            T = defaultRow('Background');
        else
            newRow = defaultRow(nR);
            % Columns the user added to the .xlsx themselves are kept; give
            % the new row an empty value in them so the rows can be joined.
            extra = setdiff(S.Master_table.Properties.VariableNames, TABLE_COLS, 'stable');
            for e = 1:numel(extra)
                col = S.Master_table.(extra{e});
                if iscell(col), newRow.(extra{e}) = {''};
                elseif isnumeric(col), newRow.(extra{e}) = NaN;
                else, newRow.(extra{e}) = col(1); end
            end
            newRow = newRow(:, S.Master_table.Properties.VariableNames);
            T = [S.Master_table; newRow];
        end
        if S.nSamples == 0, applyTable(T); else, applyTable(T, [1:S.nSamples, 0]); end
        saveTableToDisk();
    end

    function onDeleteRow(~, ~)
        if isempty(selectedRow) || S.nSamples == 0 || selectedRow > S.nSamples, return; end
        T = S.Master_table;
        if selectedRow == 1 && height(T) > 1
            logMsg(sprintf('Background row deleted - "%s" is now the background (row 1).', T.Sample_name{2}));
        end
        perm = setdiff(1:S.nSamples, selectedRow);
        T(selectedRow, :) = [];
        selectedRow = [];
        applyTable(T, perm);
        saveTableToDisk();
    end

    function onMoveRow(direction)
        if isempty(selectedRow) || S.nSamples == 0 || selectedRow > S.nSamples, return; end
        target = selectedRow + direction;
        if target < 1 || target > S.nSamples, return; end
        T = S.Master_table;
        tmp = T(selectedRow, :);
        T(selectedRow, :) = T(target, :);
        T(target, :) = tmp;
        if selectedRow == 1 || target == 1
            logMsg(sprintf('"%s" is now the background (row 1).', T.Sample_name{1}));
        end
        perm = 1:S.nSamples; perm([selectedRow target]) = perm([target selectedRow]);
        selectedRow = target;
        applyTable(T, perm);
        saveTableToDisk();
    end

    function onDuplicateRow(~, ~)
        if isempty(selectedRow) || S.nSamples == 0 || selectedRow > S.nSamples, return; end
        T = S.Master_table;
        row = T(selectedRow, :);
        row.Sample_name{1} = [row.Sample_name{1}, '_copy'];
        T = [T(1:selectedRow,:); row; T(selectedRow+1:end,:)];
        applyTable(T, [1:selectedRow, selectedRow, selectedRow+1:S.nSamples]);
        saveTableToDisk();
    end

    function onSetBackground(~, ~)
        if isempty(selectedRow) || selectedRow == 1 || S.nSamples == 0 || selectedRow > S.nSamples, return; end
        T = S.Master_table;
        row = T(selectedRow, :);
        T(selectedRow, :) = [];
        T = [row; T];
        logMsg(sprintf('"%s" moved to row 1 (background).', row.Sample_name{1}));
        perm = [selectedRow, setdiff(1:S.nSamples, selectedRow)];
        selectedRow = 1;
        applyTable(T, perm);
        saveTableToDisk();
    end

    % ── Processing control ───────────────────────────────────────────

    function onProcessData(~, ~)
        if S.nSamples == 0, logMsg('No master table loaded.'); return; end
        processBtn.Enable = 'off';
        processStatus.String = 'Processing...';
        processStatus.ForegroundColor = [0.0 0.4 0.8];
        drawnow;
        try
            clearProcessedData();   % drop arrays from a previous run (e.g. a detector that is no longer used)
            S.rawStale = false;
            step1_detectActivity();
            step2_readData();
            step3_computeI0();
            step4_subtractBackground();
            step4b_rebinSmooth();
            step5_buildMerged();
            refreshTableDisplay();
            saveTableToDisk();
            S.dataProcessed = true;
            processStatus.String = 'Done - data is up to date.';
            processStatus.ForegroundColor = [0.0 0.55 0.0];
            saveBtn.Enable = 'on';
            plotSingleBtn.Enable = 'on';
            plotMergedBtn.Enable = 'on';
            logMsg('Processing complete.');
            refreshOpenBrowsers();   % show the new results in every open browser
        catch ME
            S.quietLog = false;
            S.dataProcessed = false;
            saveBtn.Enable = 'off';
            plotSingleBtn.Enable = 'off';
            plotMergedBtn.Enable = 'off';
            processStatus.String = ['ERROR: ', ME.message];
            processStatus.ForegroundColor = [0.7 0 0];
            logMsg(['Processing error: ', ME.message]);
            markBrowsersOutdated();   % their data was cleared at the start of the run
        end
        processBtn.Enable = 'on';
    end

    function invalidateFromStep(sFrom)
        % Mark data as stale when a change requires reprocessing.
        % sFrom == 6 means only export is stale (live recompute was done),
        % so we leave the status green. Anything earlier forces reprocess.
        if sFrom <= 5
            S.dataProcessed = false;
            saveBtn.Enable = 'off';
            plotMergedBtn.Enable = 'off';
            % Steps 1-3 (file names / raw data / I0) make the single-detector
            % data stale too.
            if sFrom <= 3, plotSingleBtn.Enable = 'off'; end
            processStatus.String = 'Parameters changed - click Process Data to update.';
            processStatus.ForegroundColor = [0.75 0.45 0.0];
        end
    end

    function onSaveExport(~, ~)
        if ~isfield(S,'dataProcessed') || ~S.dataProcessed
            logMsg('No processed data yet. Run Process Data first.');
            return
        end
        showSaveExportDialog();
    end

    function showSaveExportDialog()
        dlg = figure('Name','Save / Export','NumberTitle','off', ...
            'MenuBar','none','ToolBar','none','Position',[280 100 540 720], ...
            'WindowStyle','modal','Resize','off');

        % Project name row
        uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.04 0.940 0.30 0.048],'String','Project name:', ...
            'FontSize',12,'FontWeight','bold','HorizontalAlignment','left');
        projEdit = uicontrol(dlg,'Style','edit','Units','normalized', ...
            'Position',[0.36 0.942 0.60 0.048],'FontSize',12,'String','', ...
            'TooltipString','Prefix added to all exported file names (e.g. "run042")');

        % Output folder row
        uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.04 0.880 0.30 0.048],'String','Output folder:', ...
            'FontSize',12,'FontWeight','bold','HorizontalAlignment','left');
        defaultOut = fullfile(cfg.DataFolder, cfg.exportFolder);
        outFolderEdit = uicontrol(dlg,'Style','edit','Units','normalized', ...
            'Position',[0.04 0.820 0.74 0.048],'FontSize',12,'String',defaultOut);
        uicontrol(dlg,'Style','pushbutton','String','...','Units','normalized', ...
            'Position',[0.79 0.820 0.17 0.048],'FontSize',12, ...
            'Callback',@(~,~) browseSaveFolder());

        % Section label
        uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.04 0.758 0.92 0.048],'String','Select outputs to save:', ...
            'FontSize',12,'FontWeight','bold','HorizontalAlignment','left');

        % Left column: raw + subtracted
        function h = ck(pos, label, avail)
            h = uicontrol(dlg,'Style','checkbox','Units','normalized', ...
                'Position',[pos(1) pos(2) 0.44 0.058],'String',label,'FontSize',12, ...
                'Value',avail,'Enable',iif(avail,'on','off'));
        end
        avSublowQ   = S.haslowQ   && isfield(S,'IntlowQSub')   && any(S.activelowQ(2:end)   & S.activelowQ(1));
        avSubmidQ = S.hasmidQ && isfield(S,'IntmidQSub') && any(S.activemidQ(2:end) & S.activemidQ(1));
        avSubhighQ  = S.hashighQ  && isfield(S,'InthighQSub')  && any(S.activehighQ(2:end)  & S.activehighQ(1));
        chkRawlowQ  = ck([0.04 0.738],'Raw lowQ',          S.haslowQ);
        chkRawmidQ  = ck([0.04 0.683],'Raw midQ',         S.hasmidQ);
        chkRawhighQ   = ck([0.04 0.628],'Raw highQ',          S.hashighQ);
        chkSublowQ  = ck([0.04 0.553],'Subtracted lowQ',    avSublowQ);
        chkSubmidQ  = ck([0.04 0.498],'Subtracted midQ',  avSubmidQ);
        chkSubhighQ   = ck([0.04 0.443],'Subtracted highQ',   avSubhighQ);

        % Rebinned / smoothed subtracted (available only when step4b was run)
        avReblowQ   = avSublowQ   && isfield(S,'qlowQRebCell')   && any(~cellfun(@isempty,S.qlowQRebCell));
        avRebmidQ = avSubmidQ && isfield(S,'qmidQRebCell') && any(~cellfun(@isempty,S.qmidQRebCell));
        avRebhighQ  = avSubhighQ  && isfield(S,'qhighQRebCell')  && any(~cellfun(@isempty,S.qhighQRebCell));
        chkReblowQ  = ck([0.04 0.373],'Rebinned/Smoothed lowQ',   avReblowQ);
        chkRebmidQ  = ck([0.04 0.318],'Rebinned/Smoothed midQ', avRebmidQ);
        chkRebhighQ   = ck([0.04 0.263],'Rebinned/Smoothed highQ',  avRebhighQ);

        % Right column: merged + table + mat
        hasSAXS = any(ismember(S.sampleType,{'SAXS','lowQ','midQ'}));
        hasFull  = any(ismember(S.sampleType,{'full','lowQ_highQ'}));
        hasLA    = any(ismember(S.sampleType,{'large_angle','highQ'}));
        chkSAXS  = ck([0.54 0.738],'SAXS merged',           hasSAXS);
        chkFull  = ck([0.54 0.683],'Full merged',            hasFull);
        chkLA    = ck([0.54 0.628],'Large angle',            hasLA);
        chkTable = ck([0.54 0.553],'Master table (.xlsx)',   true);
        chkMat   = ck([0.54 0.498],'All processed data (.mat)', true);
        chkWS    = ck([0.54 0.443],'Export to MATLAB workspace', true);

        % How the curves (raw, subtracted, rebinned, merged) are written:
        % one file per output type with all samples side by side, and/or
        % one file per curve named <type>_<sample name>.dat
        uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.54 0.378 0.44 0.045],'String','Write curves as:', ...
            'FontSize',12,'FontWeight','bold','HorizontalAlignment','left');
        chkTogether = uicontrol(dlg,'Style','checkbox','Units','normalized', ...
            'Position',[0.54 0.318 0.44 0.058],'String','All curves in one file','FontSize',12, ...
            'Value',1,'TooltipString','One file per output type, e.g. subtracted_lowQ.dat with all samples');
        chkSeparate = uicontrol(dlg,'Style','checkbox','Units','normalized', ...
            'Position',[0.54 0.263 0.44 0.058],'String','One file per curve','FontSize',12, ...
            'Value',0,'TooltipString','One file per sample, named TYPE_SAMPLENAME.dat, e.g. subtracted_lowQ_BSA.dat');

        % Q unit override
        uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.04 0.195 0.38 0.055],'String','Output q unit:', ...
            'FontSize',12,'HorizontalAlignment','left');
        qChoices = {'nm-1','A-1'};
        qVal = find(strcmp(qChoices, cfg.outputQUnit), 1); if isempty(qVal), qVal=1; end
        qUnitPop = uicontrol(dlg,'Style','popupmenu','Units','normalized', ...
            'Position',[0.42 0.198 0.22 0.055],'String',qChoices,'Value',qVal,'FontSize',12);

        % Status
        saveMsgLbl = uicontrol(dlg,'Style','text','Units','normalized', ...
            'Position',[0.04 0.110 0.92 0.075],'FontSize',12,'HorizontalAlignment','left', ...
            'String','','ForegroundColor',[0.0 0.55 0.0]);

        % Buttons
        uicontrol(dlg,'Style','pushbutton','String','Save Selected','Units','normalized', ...
            'Position',[0.04 0.030 0.43 0.105],'FontSize',12,'FontWeight','bold', ...
            'BackgroundColor',[0.75 0.93 0.75],'Callback',@doSave);
        uicontrol(dlg,'Style','pushbutton','String','Cancel','Units','normalized', ...
            'Position',[0.53 0.030 0.43 0.105],'FontSize',12,'Callback',@(~,~) close(dlg));

        function browseSaveFolder()
            d = uigetdir(outFolderEdit.String,'Select output folder');
            if ~isequal(d,0), outFolderEdit.String = d; end
        end

        function doSave(~,~)
            outDir = strtrim(outFolderEdit.String);
            projRaw = strtrim(projEdit.String);
            if isempty(projRaw)
                pfx = '';
            else
                % Sanitise: keep only letters, digits, underscores; replace anything else with _
                safe = regexprep(projRaw, '[^a-zA-Z0-9_]', '_');
                pfx  = [safe, '_'];
            end
            if isempty(outDir)
                saveMsgLbl.String = 'Please set an output folder.';
                saveMsgLbl.ForegroundColor = [0.7 0 0]; return
            end
            if ~exist(outDir,'dir')
                [ok,msg] = mkdir(outDir);
                if ~ok
                    saveMsgLbl.String = ['Cannot create folder: ', msg];
                    saveMsgLbl.ForegroundColor = [0.7 0 0]; return
                end
            end
            if qUnitPop.Value == 2, qOutFactor = 0.1; qLabel = 'q_A^-1';
            else,                    qOutFactor = 1;   qLabel = 'q_nm^-1'; end
            T = S.Master_table;
            sampleNamesSub = T.Sample_name(2:end);
            saved = {};
            usedNames = {};               % file names written in this run (one file per curve)
            perType  = logical(chkTogether.Value);
            perCurve = logical(chkSeparate.Value);
            curveChecks = [chkRawlowQ, chkRawmidQ, chkRawhighQ, chkSublowQ, chkSubmidQ, chkSubhighQ, ...
                           chkReblowQ, chkRebmidQ, chkRebhighQ, chkSAXS, chkFull, chkLA];
            if ~perType && ~perCurve && any([curveChecks.Value])
                saveMsgLbl.String = 'Tick "All curves in one file" and/or "One file per curve".';
                saveMsgLbl.ForegroundColor = [0.7 0 0]; return
            end
            try
                % Build safe per-detector variables -- only access S fields
                % that exist (has* flag is set by step1_detectActivity).
                if S.haslowQ
                    qlowQ_e=S.qlowQ; IlowQ_e=S.IntlowQ; dIlowQ_e=S.dIntlowQ;
                    alowQ=S.activelowQ; IlowQS=S.IntlowQSub; dIlowQS=S.dIntlowQSub;
                else
                    qlowQ_e=[]; IlowQ_e=[]; dIlowQ_e=[];
                    alowQ=false(S.nSamples,1); IlowQS=[]; dIlowQS=[];
                end
                if S.hasmidQ
                    qmidQ_e=S.qmidQ; ImidQ_e=S.IntmidQ; dImidQ_e=S.dIntmidQ;
                    amidQ=S.activemidQ; ImidQS=S.IntmidQSub; dImidQS=S.dIntmidQSub;
                else
                    qmidQ_e=[]; ImidQ_e=[]; dImidQ_e=[];
                    amidQ=false(S.nSamples,1); ImidQS=[]; dImidQS=[];
                end
                if S.hashighQ
                    qhighQ_e=S.qhighQ; IhighQ_e=S.InthighQ; dIhighQ_e=S.dInthighQ;
                    ahighQ=S.activehighQ; IhighQS=S.InthighQSub; dIhighQS=S.dInthighQSub;
                else
                    qhighQ_e=[]; IhighQ_e=[]; dIhighQ_e=[];
                    ahighQ=false(S.nSamples,1); IhighQS=[]; dIhighQS=[];
                end

                if chkRawlowQ.Value && S.haslowQ
                    if perType
                        writeDat(fullfile(outDir,sprintf('%sraw_lowQ.dat', pfx)), ...
                            qlowQ_e(:,find(alowQ,1))*qOutFactor, ...
                            IlowQ_e(:,alowQ), dIlowQ_e(:,alowQ), T.Sample_name(alowQ), qLabel);
                        saved{end+1} = sprintf('%sraw_lowQ.dat', pfx);
                    end
                    if perCurve
                        for r = find(alowQ)'
                            writeCurveFile('raw_lowQ', T.Sample_name{r}, qlowQ_e(:,r), IlowQ_e(:,r), dIlowQ_e(:,r));
                        end
                    end
                end
                if chkRawmidQ.Value && S.hasmidQ
                    if perType
                        writeDat(fullfile(outDir,sprintf('%sraw_midQ.dat', pfx)), ...
                            qmidQ_e(:,find(amidQ,1))*qOutFactor, ...
                            ImidQ_e(:,amidQ), dImidQ_e(:,amidQ), T.Sample_name(amidQ), qLabel);
                        saved{end+1} = sprintf('%sraw_midQ.dat', pfx);
                    end
                    if perCurve
                        for r = find(amidQ)'
                            writeCurveFile('raw_midQ', T.Sample_name{r}, qmidQ_e(:,r), ImidQ_e(:,r), dImidQ_e(:,r));
                        end
                    end
                end
                if chkRawhighQ.Value && S.hashighQ
                    if perType
                        writeDat(fullfile(outDir,sprintf('%sraw_highQ.dat', pfx)), ...
                            qhighQ_e(:,find(ahighQ,1))*qOutFactor, ...
                            IhighQ_e(:,ahighQ), dIhighQ_e(:,ahighQ), T.Sample_name(ahighQ), qLabel);
                        saved{end+1} = sprintf('%sraw_highQ.dat', pfx);
                    end
                    if perCurve
                        for r = find(ahighQ)'
                            writeCurveFile('raw_highQ', T.Sample_name{r}, qhighQ_e(:,r), IhighQ_e(:,r), dIhighQ_e(:,r));
                        end
                    end
                end

                detSpecs = {chkSublowQ,'lowQ', alowQ,qlowQ_e; ...
                            chkSubmidQ,'midQ',amidQ, qmidQ_e; ...
                            chkSubhighQ, 'highQ', ahighQ,  qhighQ_e};
                subData  = {IlowQS,dIlowQS; ImidQS,dImidQS; IhighQS,dIhighQS};
                for di = 1:3
                    if detSpecs{di,1}.Value
                        act = detSpecs{di,3};
                        mask = act(2:end) & act(1);
                        if any(mask) && perType
                            fname = [pfx, 'subtracted_',detSpecs{di,2},'.dat'];
                            writeDat(fullfile(outDir,fname), ...
                                detSpecs{di,4}(:,find(act,1))*qOutFactor, ...
                                subData{di,1}(:,mask), subData{di,2}(:,mask), ...
                                sampleNamesSub(mask), qLabel);
                            saved{end+1} = fname;
                        end
                        if any(mask) && perCurve
                            for k = find(mask)'
                                writeCurveFile(['subtracted_',detSpecs{di,2}], sampleNamesSub{k}, ...
                                    detSpecs{di,4}(:,k+1), subData{di,1}(:,k), subData{di,2}(:,k));
                            end
                        end
                    end
                end

                % ── Rebinned / smoothed subtracted ───────────────────────────
                rebSpecs = {chkReblowQ,'lowQ',alowQ; chkRebmidQ,'midQ',amidQ; chkRebhighQ,'highQ',ahighQ};
                for di = 1:3
                    if ~rebSpecs{di,1}.Value, continue; end
                    det  = rebSpecs{di,2};
                    act  = rebSpecs{di,3};
                    mask = act(2:end) & act(1);   % same rule as the subtracted export
                    if ~any(mask), continue; end
                    sampleIdx = find(mask);
                    qCols = {}; ICols = {}; dICols = {}; colNames = {};
                    for si = 1:numel(sampleIdx)
                        k = sampleIdx(si);
                        [qk, Ik, dIk] = getRebinnedOrSub(k, det);
                        if isempty(qk), continue; end
                        qCols{end+1}  = qk(:) * qOutFactor;
                        ICols{end+1}  = Ik(:);
                        dICols{end+1} = dIk(:);
                        colNames{end+1} = T.Sample_name{k+1};
                        if perCurve
                            writeCurveFile(['rebinnedsmoothed_', det], T.Sample_name{k+1}, qk(:), Ik(:), dIk(:));
                        end
                    end
                    if isempty(qCols) || ~perType, continue; end
                    fname = [pfx, 'rebinnedsmoothed_', det, '.dat'];
                    writeRebinnedDat(fullfile(outDir, fname), ...
                        qCols, ICols, dICols, colNames);
                    saved{end+1} = fname;
                end

                mergedSpecs = {chkSAXS,{'SAXS','lowQ','midQ'},  'SAXS_merged'; ...
                               chkFull, {'full','lowQ_highQ'},       'full_merged'; ...
                               chkLA,   {'large_angle','highQ'},     'large_angle'};
                for mi = 1:3
                    if mergedSpecs{mi,1}.Value
                        typs = mergedSpecs{mi,2};
                        mask = ismember(S.sampleType, typs);
                        if any(mask)
                            if any(ismember(typs,{'SAXS','lowQ','midQ'}))
                                qM = S.qSAXS; IM = S.IntSAXS; dIM = S.dIntSAXS; npts = S.nptsSAXS;
                            else
                                qM = S.qFull; IM = S.IntFull; dIM = S.dIntFull; npts = S.nptsFull;
                            end
                            idxL = find(mask); maxN = max(npts(idxL)); nv = numel(idxL);
                            IO = NaN(maxN,nv); dIO = NaN(maxN,nv); qO = NaN(maxN,nv); jj = 0;
                            for kk = idxL
                                jj = jj+1;
                                n_k = npts(kk);
                                qO(1:n_k,jj)   = qM(1:n_k,kk)*qOutFactor;
                                IO(1:n_k,jj)   = IM(1:n_k,kk);
                                dIO(1:n_k,jj)  = dIM(1:n_k,kk);
                                if perCurve
                                    writeCurveFile(mergedSpecs{mi,3}, sampleNamesSub{kk}, ...
                                        qM(1:n_k,kk), IM(1:n_k,kk), dIM(1:n_k,kk));
                                end
                            end
                            if perType
                                % Always per-sample q columns (merged curves have
                                % different q grids) - also when only one sample.
                                fname = [pfx, mergedSpecs{mi,3}, '.dat'];
                                writeDat(fullfile(outDir,fname), ...
                                    qO, IO, dIO, sampleNamesSub(mask), qLabel, true);
                                saved{end+1} = fname;
                            end
                        end
                    end
                end
                if chkTable.Value
                    [~,baseName] = fileparts(cfg.masterTableFile);
                    if isempty(baseName), baseName = 'Master_table'; end
                    outXlsx = fullfile(outDir,[pfx, baseName,'_updated.xlsx']);
                    writetable(T, outXlsx);
                    saved{end+1} = [pfx, baseName,'_updated.xlsx'];
                end
                if chkMat.Value
                    [~,baseName] = fileparts(cfg.masterTableFile);
                    if isempty(baseName), baseName = 'Master_table'; end
                    outMat = fullfile(outDir,[pfx, baseName,'_data.mat']);
                    matData.Master_table = T;
                    matData.sampleType   = S.sampleType;
                    if S.haslowQ
                        matData.qlowQ     = S.qlowQ;
                        matData.IntlowQ   = S.IntlowQ;
                        matData.dIntlowQ  = S.dIntlowQ;
                    end
                    if S.hasmidQ
                        matData.qmidQ   = S.qmidQ;
                        matData.IntmidQ  = S.IntmidQ;
                        matData.dIntmidQ = S.dIntmidQ;
                    end
                    if S.hashighQ
                        matData.qhighQ    = S.qhighQ;
                        matData.InthighQ  = S.InthighQ;
                        matData.dInthighQ = S.dInthighQ;
                    end
                    if isfield(S,'IntlowQSub')
                        matData.IntlowQSub  = S.IntlowQSub;
                        matData.dIntlowQSub = S.dIntlowQSub;
                    end
                    if isfield(S,'IntmidQSub')
                        matData.IntmidQSub  = S.IntmidQSub;
                        matData.dIntmidQSub = S.dIntmidQSub;
                    end
                    if isfield(S,'InthighQSub')
                        matData.InthighQSub  = S.InthighQSub;
                        matData.dInthighQSub = S.dInthighQSub;
                    end
                    if isfield(S,'qSAXS') && any(S.nptsSAXS > 0)
                        matData.qSAXS    = S.qSAXS;
                        matData.IntSAXS  = S.IntSAXS;
                        matData.dIntSAXS = S.dIntSAXS;
                        matData.nptsSAXS = S.nptsSAXS;
                    end
                    if isfield(S,'qFull') && any(S.nptsFull > 0)
                        matData.qFull    = S.qFull;
                        matData.IntFull  = S.IntFull;
                        matData.dIntFull = S.dIntFull;
                        matData.nptsFull = S.nptsFull;
                    end
                    save(outMat, '-struct', 'matData');
                    saved{end+1} = [pfx, baseName,'_data.mat'];
                end
                if isempty(saved) && ~chkWS.Value
                    saveMsgLbl.String = 'Nothing selected.';
                    saveMsgLbl.ForegroundColor = [0.6 0.4 0.0];
                else
                    % Export to MATLAB workspace — same variable layout as the .mat export
                    if chkWS.Value
                        assignin('base','Master_table', S.Master_table);
                        assignin('base','sampleType',   S.sampleType);
                        % Raw detector arrays (nq x nRows, row 1 = background)
                        if S.haslowQ
                            assignin('base','qlowQ',    S.qlowQ);
                            assignin('base','IntlowQ',  S.IntlowQ);
                            assignin('base','dIntlowQ', S.dIntlowQ);
                        end
                        if S.hasmidQ
                            assignin('base','qmidQ',    S.qmidQ);
                            assignin('base','IntmidQ',  S.IntmidQ);
                            assignin('base','dIntmidQ', S.dIntmidQ);
                        end
                        if S.hashighQ
                            assignin('base','qhighQ',    S.qhighQ);
                            assignin('base','InthighQ',  S.InthighQ);
                            assignin('base','dInthighQ', S.dInthighQ);
                        end
                        % Subtracted arrays (nq x nCurves, columns = samples only)
                        if S.haslowQ && isfield(S,'IntlowQSub')
                            assignin('base','IntlowQSub',  S.IntlowQSub);
                            assignin('base','dIntlowQSub', S.dIntlowQSub);
                        end
                        if S.hasmidQ && isfield(S,'IntmidQSub')
                            assignin('base','IntmidQSub',  S.IntmidQSub);
                            assignin('base','dIntmidQSub', S.dIntmidQSub);
                        end
                        if S.hashighQ && isfield(S,'InthighQSub')
                            assignin('base','InthighQSub',  S.InthighQSub);
                            assignin('base','dInthighQSub', S.dInthighQSub);
                        end
                        % Merged SAXS (nq x nCurves, NaN-padded; nptsSAXS = valid lengths)
                        if isfield(S,'qSAXS') && any(S.nptsSAXS > 0)
                            assignin('base','qSAXS',    S.qSAXS);
                            assignin('base','IntSAXS',  S.IntSAXS);
                            assignin('base','dIntSAXS', S.dIntSAXS);
                            assignin('base','nptsSAXS', S.nptsSAXS);
                        end
                        % Merged Full (nq x nCurves, NaN-padded; nptsFull = valid lengths)
                        if isfield(S,'qFull') && any(S.nptsFull > 0)
                            assignin('base','qFull',    S.qFull);
                            assignin('base','IntFull',  S.IntFull);
                            assignin('base','dIntFull', S.dIntFull);
                            assignin('base','nptsFull', S.nptsFull);
                        end
                        logMsg('Exported processed data to MATLAB workspace (same layout as .mat export).');
                        saved{end+1} = 'MATLAB workspace';
                    end
                    nFiles = sum(~strcmp(saved, 'MATLAB workspace'));
                    if nFiles > 0
                        logMsg(sprintf('Exported %d file(s) to %s', nFiles, outDir));
                    end
                    close(dlg);
                end
            catch ME2
                saveMsgLbl.String = ['Error: ', ME2.message];
                saveMsgLbl.ForegroundColor = [0.7 0 0];
                logMsg(['Export error: ', ME2.message]);
            end

            function writeCurveFile(typeName, sampleName, q, I, dI)
                % One curve -> [pfx]<type>_<sample name>.dat with the
                % columns q, I, I_error (rows without a valid q are dropped).
                % Characters not allowed in file names become "_"; a name
                % used twice in this export gets _2, _3, ...
                cfSafe = regexprep(strtrim(char(sampleName)), '[^A-Za-z0-9_.\-]', '_');
                if isempty(cfSafe), cfSafe = 'sample'; end
                cfBase  = [pfx, typeName, '_', cfSafe];
                cfFile = [cfBase, '.dat']; cfN = 1;
                while any(strcmpi(usedNames, cfFile))
                    cfN = cfN + 1; cfFile = sprintf('%s_%d.dat', cfBase, cfN);
                end
                usedNames{end+1} = cfFile;
                cfOk = isfinite(q(:));
                writeDat(fullfile(outDir, cfFile), q(cfOk)*qOutFactor, I(cfOk), dI(cfOk), ...
                    {char(sampleName)}, qLabel);
                saved{end+1} = cfFile;
            end
        end
    end

    % ── Live per-sample recompute helpers ────────────────────────────

    function ok = canLiveSubtract()
        % True when raw data and I0 values have been loaded (steps 2+3 done)
        ok = isfield(S,'IntlowQSub') || isfield(S,'IntmidQSub') || isfield(S,'InthighQSub');
    end

    function ok = canLiveMerge()
        % True when merged arrays have been allocated (step 5 done at least once).
        % highQ-only runs have an empty qSAXS but a valid qFull.
        ok = isfield(S,'sampleType') && isfield(S,'qSAXS') && ...
             (~isempty(S.qSAXS) || isfield(S,'qFull'));
    end

    function rebuildMergedForSample(k)
        % Rebuild the merged curve(s) of one sample. Single place for this
        % logic so every live-update path behaves the same.
        if ~canLiveMerge(), return; end
        try
            buildSAXSForSample(k);
            if S.hashighQ && isfield(S,'qFull'), buildFullForSample(k); end
        catch ME
            % e.g. a join point outside the data range: report in the GUI
            % log instead of only in the MATLAB command window. The merged
            % curve keeps its previous state until a valid value is entered.
            logMsg(['ERROR: ', ME.message]);
        end
    end

    function clearProcessedData()
        % Remove arrays derived from a previous Process Data run, so a
        % detector that is no longer used cannot leak stale data into the
        % export, the .mat file or the browsers.
        flds = {'qlowQ','IntlowQ','dIntlowQ','IntlowQSub','dIntlowQSub','qUnitlowQ', ...
                'qmidQ','IntmidQ','dIntmidQ','IntmidQSub','dIntmidQSub','qUnitmidQ', ...
                'qhighQ','InthighQ','dInthighQ','InthighQSub','dInthighQSub','qUnithighQ', ...
                'qlowQRebCell','IntlowQRebCell','dIntlowQRebCell', ...
                'qmidQRebCell','IntmidQRebCell','dIntmidQRebCell', ...
                'qhighQRebCell','InthighQRebCell','dInthighQRebCell', ...
                'qSAXS','IntSAXS','dIntSAXS','qFull','IntFull','dIntFull','sampleType'};
        S = rmfield(S, flds(isfield(S, flds)));
        S.nqlowQ = 0; S.nqmidQ = 0; S.nqhighQ = 0;
        S.nptsSAXS = zeros(1, max(1,S.nCurves));
        S.nptsFull = zeros(1, max(1,S.nCurves));
        S.wavelength_nm = 0;
    end

    function liveSubtractSample(k)
        % Recompute subtracted curves for sample k using current master table.
        % Applies measurement time and sample thickness normalisation before
        % subtraction. When I0 = 0 the SubtractionScalingFactor is used directly.
        if ~canLiveSubtract(), return; end
        i = k + 1;
        T = S.Master_table;
        if S.haslowQ && S.activelowQ(i) && S.activelowQ(1) && isfield(S,'IntlowQSub')
            f    = sfactor(T.I0_lowQ(i), T.I0_lowQ(1), T.SubtractionScalingFactorlowQ(i));
            nf_s = normFactor(T.MeasurementTime_lowQ(i), T.SampleThickness_lowQ(i));
            nf_b = normFactor(T.MeasurementTime_lowQ(1),  T.SampleThickness_lowQ(1));
            Is = S.IntlowQ(:,i)/nf_s;  dIs = S.dIntlowQ(:,i)/nf_s;
            Ib = S.IntlowQ(:,1)/nf_b;  dIb = S.dIntlowQ(:,1)/nf_b;
            S.IntlowQSub(:,k)  = Is  - f*Ib;
            S.dIntlowQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
            rebinSmoothSample(k,'lowQ');
        end
        if S.hasmidQ && S.activemidQ(i) && S.activemidQ(1) && isfield(S,'IntmidQSub')
            f    = sfactor(T.I0_midQ(i), T.I0_midQ(1), T.SubtractionScalingFactormidQ(i));
            nf_s = normFactor(T.MeasurementTime_midQ(i), T.SampleThickness_midQ(i));
            nf_b = normFactor(T.MeasurementTime_midQ(1),  T.SampleThickness_midQ(1));
            Is = S.IntmidQ(:,i)/nf_s;  dIs = S.dIntmidQ(:,i)/nf_s;
            Ib = S.IntmidQ(:,1)/nf_b;  dIb = S.dIntmidQ(:,1)/nf_b;
            S.IntmidQSub(:,k)  = Is  - f*Ib;
            S.dIntmidQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
            rebinSmoothSample(k,'midQ');
        end
        if S.hashighQ && S.activehighQ(i) && S.activehighQ(1) && isfield(S,'InthighQSub')
            f    = sfactor(T.I0_highQ(i), T.I0_highQ(1), T.SubtractionScalingFactorhighQ(i));
            nf_s = normFactor(T.MeasurementTime_highQ(i), T.SampleThickness_highQ(i));
            nf_b = normFactor(T.MeasurementTime_highQ(1),  T.SampleThickness_highQ(1));
            Is = S.InthighQ(:,i)/nf_s;  dIs = S.dInthighQ(:,i)/nf_s;
            Ib = S.InthighQ(:,1)/nf_b;  dIb = S.dInthighQ(:,1)/nf_b;
            S.InthighQSub(:,k)  = Is  - f*Ib;
            S.dInthighQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
            rebinSmoothSample(k,'highQ');
        end
    end

    function f = sfactor(I0_s, I0_b, sf)
        % Effective subtraction factor; when I0 is not available use sf directly.
        if I0_b > 0 && I0_s > 0, f = (I0_s/I0_b)*sf; else, f = sf; end
    end

    function liveRecomputeSample(k)
        % Subtraction → SAXS merge → Full merge for ONE sample, in-place.
        if ~canLiveSubtract(), return; end
        liveSubtractSample(k);
        rebuildMergedForSample(k);
    end

    % ── Browser registry ─────────────────────────────────────────────
    %   Every open curve browser registers itself (registerBrowser): kind
    %   ('single' / 'merged'), detector, its update function
    %   updateFn(j, q_nm, I) for curve j, the master-table row of each curve
    %   and its figure. Live changes are pushed to all matching browsers;
    %   after Process Data or a row operation every browser is refreshed.

    function registerBrowser(kind, det, fn, rowIdx_in, figH)
        pruneBrowsers();
        S.browsers{end+1} = struct('kind', kind, 'det', det, 'fn', fn, ...
            'rowIdx', rowIdx_in, 'fig', figH);
    end

    function pruneBrowsers()
        % Forget browsers the user has closed.
        if ~isfield(S,'browsers'), S.browsers = {}; return; end
        keep = cellfun(@(b) isgraphics(b.fig), S.browsers);
        S.browsers = S.browsers(keep);
    end

    function pushToBrowsers(kind, det, k, qNew, INew)
        pruneBrowsers();
        for b = 1:numel(S.browsers)
            B = S.browsers{b};
            if ~strcmp(B.kind, kind) || (strcmp(kind,'single') && ~strcmp(B.det, det)), continue; end
            j = find(B.rowIdx == k+1, 1);
            if isempty(j), continue; end
            try
                B.fn(j, qNew, INew);
            catch
            end
        end
    end

    function pushToMergedBrowser(k)
        if ~isfield(S,'sampleType') || k < 1 || k > numel(S.sampleType), return; end
        switch S.sampleType{k}
            case {'SAXS','lowQ','midQ'}
                if S.nptsSAXS(k) == 0, return; end
                qNew = S.qSAXS(1:S.nptsSAXS(k), k);
                INew = S.IntSAXS(1:S.nptsSAXS(k), k);
            case {'full','large_angle','highQ','lowQ_highQ'}
                if ~isfield(S,'nptsFull') || S.nptsFull(k) == 0, return; end
                qNew = S.qFull(1:S.nptsFull(k), k);
                INew = S.IntFull(1:S.nptsFull(k), k);
            otherwise
                return
        end
        pushToBrowsers('merged', '', k, qNew, INew);
    end

    function pushToSingleDetBrowser(k, det)
        % Use rebinned/smoothed data if available, else raw subtracted.
        [qNew, INew, ~] = getRebinnedOrSub(k, det);
        if isempty(qNew) || all(isnan(INew)), return; end
        pushToBrowsers('single', det, k, qNew, INew);
    end

    function refreshOpenBrowsers()
        % Re-open every browser with the current data (new curves, removed
        % curves, new order), restoring its window position and view
        % (units, q^n, axis scales and limits, offsets, visibility).
        pruneBrowsers();
        old = S.browsers;
        S.browsers = {};
        S.tableGen = S.tableGen + 1;
        for b = 1:numel(old)
            B  = old{b};
            vs = [];
            try
                g = getappdata(B.fig, 'getViewState'); vs = g();
            catch
            end
            delete(B.fig);
            if strcmp(B.kind, 'single') && ~isfield(S, ['Int', B.det, 'Sub'])
                logMsg(sprintf('%s browser closed: no row of the table uses %s any more.', B.det, B.det));
                continue
            end
            try
                if strcmp(B.kind, 'single'), openSingleBrowser(B.det, vs);
                else,                        openMergedBrowser(vs);
                end
            catch ME
                logMsg(['WARNING: could not re-open a curve browser: ', ME.message]);
            end
        end
    end

    function markDataStale()
        % Files or data settings changed after Process Data: the processed
        % data no longer match the table. Open browsers are marked outdated
        % and row operations no longer re-use the old data.
        if ~canLiveSubtract(), return; end
        if ~S.rawStale
            S.rawStale = true;
            markBrowsersOutdated();
        end
    end

    function markBrowsersOutdated()
        % The table no longer matches the open browsers (new / loaded table,
        % changed file names or data settings): keep them open but block
        % their edits until Process Data refreshes them.
        S.tableGen = S.tableGen + 1;
        pruneBrowsers();
        tag = ' [outdated - click Process Data]';
        for b = 1:numel(S.browsers)
            f = S.browsers{b}.fig;
            if ~endsWith(f.Name, tag), f.Name = [f.Name, tag]; end
        end
    end

    function ok = browserCurrent(gen)
        ok = (gen == S.tableGen);
        if ~ok
            logMsg(['This browser no longer matches the table - change not applied. ', ...
                'Click Process Data to refresh it.']);
        end
    end

    function ok = guardSF(gen, r, d, v)
        ok = browserCurrent(gen);
        if ok, onScalingFactorChanged(r, d, v); end
    end

    function guardRS(gen, r, d, nb, lb, sw)
        if browserCurrent(gen), onRebinSmoothChanged(r, d, nb, lb, sw); end
    end

    function [qNew, INew] = guardMF(gen, r, c, v)
        qNew = []; INew = [];
        if browserCurrent(gen), [qNew, INew] = onMergingFactorChanged(r, c, v); end
    end

    % ── Plot callbacks ───────────────────────────────────────────────

    function onPlotSingleDetector(~, ~)
        choice = pickDetector('Plot Single Detector - choose detector');
        if isempty(choice), return; end
        openSingleBrowser(choice, []);
    end

    function openSingleBrowser(choice, viewState)
        % Browser shows: background (raw, row 1) + samples (subtracted).
        % The Edit button is disabled for the background row automatically.
        switch choice
            case 'lowQ'
                if ~isfield(S,'IntlowQSub'), logMsg('Run Process Data first.'); return; end
                actV = S.activelowQ; qMat = S.qlowQ; ISub = S.IntlowQSub; IRaw = S.IntlowQ;
            case 'midQ'
                if ~isfield(S,'IntmidQSub'), logMsg('Run Process Data first.'); return; end
                actV = S.activemidQ; qMat = S.qmidQ; ISub = S.IntmidQSub; IRaw = S.IntmidQ;
            case 'highQ'
                if ~isfield(S,'InthighQSub'), logMsg('Run Process Data first.'); return; end
                actV = S.activehighQ; qMat = S.qhighQ; ISub = S.InthighQSub; IRaw = S.InthighQ;
        end
        sampleMask = actV(2:end) & actV(1);
        sampleIdx  = find(sampleMask);
        hasBg      = actV(1);
        if ~hasBg
            logMsg(sprintf('No %s background file in row 1 - nothing to subtract or plot for %s.', choice, choice)); return
        end
        nBg = double(hasBg);
        nV  = nBg + numel(sampleIdx);
        qc = cell(1,nV); Ic = cell(1,nV); lb = cell(1,nV); masterRows = zeros(1,nV);
        names = S.Master_table.Sample_name;
        jj = 0;
        if hasBg
            jj = jj + 1;
            qc{jj} = qMat(:,1); Ic{jj} = IRaw(:,1);
            lb{jj} = [names{1}, ' (bg)']; masterRows(jj) = 1;
        end
        for si = 1:numel(sampleIdx)
            k = sampleIdx(si); jj = jj + 1;
            [qProc, IProc, ~] = getRebinnedOrSub(k, choice);
            qc{jj} = qProc; Ic{jj} = IProc;
            lb{jj} = names{k+1}; masterRows(jj) = k+1;
        end
        gen = S.tableGen;   % edits from this browser are accepted while it matches the table
        bgSubInfo.getMasterTable    = @getLiveMasterTable;
        bgSubInfo.rowIdx            = masterRows;
        bgSubInfo.detector          = choice;
        bgSubInfo.onChange          = @(r, d, v) guardSF(gen, r, d, v);
        bgSubInfo.onRebinSmooth     = @(r, d, nb, lb, sw) guardRS(gen, r, d, nb, lb, sw);
        bgSubInfo.registerRefreshFn = @(fn, f) registerBrowser('single', choice, fn, masterRows, f);
        bgSubInfo.curveKeys         = lb;
        if ~isempty(viewState), bgSubInfo.viewState = viewState; end
        bgSubInfo.getRawMatrix  = @()     getDetMatrix(choice, false);
        bgSubInfo.getSubMatrix  = @()     getDetMatrix(choice, true);
        bgSubInfo.getRawQMatrix = @()     qMat;   % un-rebinned q (nm^-1), one column per master row
        bgSubInfo.getProcessedCells = @() getProcessedCellArrays(choice, sampleMask);
        bgSubInfo.wavelength_nm     = S.wavelength_nm;
        launch_pipeline_curve_browser(qc, Ic, lb, ...
            ['Subtracted - ', detectorLabel(choice)], true, bgSubInfo);
    end

    function [qCells, ICells] = getProcessedCellArrays(det, sampleMask)
        % Returns {q_cell, I_cell} for all active samples using rebinned/smoothed
        % data if available, else subtracted. Used by on_subtract_all in browser.
        idx = find(sampleMask);
        qCells = cell(1, numel(idx));
        ICells = cell(1, numel(idx));
        for ii = 1:numel(idx)
            k = idx(ii);
            [q, I, ~] = getRebinnedOrSub(k, det);
            qCells{ii} = q;
            ICells{ii} = I;
        end
    end

    function M = getDetMatrix(det, subtracted)
        if subtracted
            switch det
                case 'lowQ',   M = S.IntlowQSub;
                case 'midQ', M = S.IntmidQSub;
                case 'highQ',  M = S.InthighQSub;
                otherwise,   M = [];
            end
        else
            switch det
                case 'lowQ',   M = S.IntlowQ;
                case 'midQ', M = S.IntmidQ;
                case 'highQ',  M = S.InthighQ;
                otherwise,   M = [];
            end
        end
    end

    function onRebinSmoothChanged(masterRowIdx, detector, newNbins, newLogBins, newWindow)
        % Write binning/smoothing params, re-run rebin + push to browser.
        % newNbins = BinNumber (0 -> file's point count), newLogBins = true
        % for 'log', false for 'linear'.
        T = S.Master_table;
        newNbins = max(0, round(newNbins));
        if newNbins == 0
            newNbins = filePointCount(masterRowIdx, detector);
        end
        if newLogBins, b = 'log'; else, b = 'linear'; end
        T.(['BinNumber', detector])(masterRowIdx)    = newNbins;
        T.(['Binning',   detector]){masterRowIdx}    = b;
        T.(['SmoothWindow_', detector])(masterRowIdx) = newWindow;
        S.Master_table = T;
        k = masterRowIdx - 1;
        % Subtraction is already up to date (onChange ran first); only the
        % rebin/smooth step and the merges depend on these parameters.
        rebinSmoothSample(k, detector);
        pushToSingleDetBrowser(k, detector);
        if canLiveMerge()
            rebuildMergedForSample(k);
            pushToMergedBrowser(k);
            invalidateFromStep(6);
        else
            invalidateFromStep(5);
        end
        refreshTableDisplay();
        saveTableToDisk();
    end
    function onScalingFactorChanged(masterRowIdx, detector, newSubScale)
        % Called from Edit-widget OR table edit. Writes the new
        % SubtractionScalingFactor, recomputes affected data in-place,
        % and pushes updates to every open browser.
        switch detector
            case 'lowQ',   col = 'SubtractionScalingFactorlowQ';
            case 'midQ', col = 'SubtractionScalingFactormidQ';
            case 'highQ',  col = 'SubtractionScalingFactorhighQ';
            otherwise, logMsg(['ERROR: unknown detector: ', detector]); return;
        end
        oldVal = S.Master_table.(col)(masterRowIdx);
        S.Master_table.(col)(masterRowIdx) = newSubScale;

        % Live recompute for this sample
        k = masterRowIdx - 1;
        liveRecomputeSample(k);

        % Push to open browsers
        pushToSingleDetBrowser(k, detector);
        if canLiveMerge()
            pushToMergedBrowser(k);
            invalidateFromStep(6);   % only export is now stale
        else
            invalidateFromStep(4);
        end

        refreshTableDisplay();
        saveTableToDisk();
        logMsg(sprintf('%s row %d: %s  %.6g -> %.6g', ...
            detectorLabel(detector), masterRowIdx, col, oldVal, newSubScale));
    end

    function onPlotMerged(~, ~)
        openMergedBrowser([]);
    end

    function openMergedBrowser(viewState)
        if ~isfield(S,'sampleType'), logMsg('No merged curves available.'); return; end
        validIdx = find(~strcmp(S.sampleType,'none'));
        if isempty(validIdx), logMsg('No merged curves available.'); return; end
        sampleNamesSub = S.Master_table.Sample_name(2:end);
        nV = numel(validIdx);
        qc = cell(1,nV); Ic = cell(1,nV); lb = cell(1,nV);
        rowIdx = zeros(1,nV); typeList = cell(1,nV);
        for j = 1:nV
            k = validIdx(j);
            switch S.sampleType{k}
                case {'SAXS','lowQ','midQ'}
                    qc{j} = S.qSAXS(1:S.nptsSAXS(k),k);
                    Ic{j} = S.IntSAXS(1:S.nptsSAXS(k),k);
                otherwise  % 'full','large_angle','highQ','lowQ_highQ'
                    qc{j} = S.qFull(1:S.nptsFull(k),k);
                    Ic{j} = S.IntFull(1:S.nptsFull(k),k);
            end
            lb{j}       = sprintf('%s (%s)', sampleNamesSub{k}, S.sampleType{k});
            rowIdx(j)   = k + 1;
            typeList{j} = S.sampleType{k};
        end
        gen = S.tableGen;
        mergeSubInfo.getMasterTable   = @getLiveMasterTable;
        mergeSubInfo.rowIdx           = rowIdx;
        mergeSubInfo.sampleType       = typeList;
        mergeSubInfo.onChange         = @(r, c, v) guardMF(gen, r, c, v);
        mergeSubInfo.registerUpdateFn = @(fn, f) registerBrowser('merged', '', fn, rowIdx, f);
        mergeSubInfo.curveKeys        = reshape(sampleNamesSub(validIdx), 1, []);
        if ~isempty(viewState), mergeSubInfo.viewState = viewState; end
        mergeSubInfo.defaultJoinSAXS  = cfg.pointOfJoining_SAXS;
        mergeSubInfo.defaultJoinFull  = cfg.pointOfJoining_Full;
        mergeSubInfo.getComponents    = @(masterRow) getScaledComponents(masterRow);
        mergeSubInfo.wavelength_nm    = S.wavelength_nm;
        launch_pipeline_curve_browser(qc, Ic, lb, 'Merged curves', true, [], mergeSubInfo);
    end

    function comps = getScaledComponents(masterRow)
        % Return the scaled component curves for one sample so the merged
        % browser can overlay them. Uses rebinned/smoothed data when available
        % (same data that buildSAXSForSample/buildFullForSample use for merging).
        k  = masterRow - 1;
        T  = S.Master_table;
        comps = struct();
        slowQ   = S.haslowQ   && isfield(S,'IntlowQSub')   && S.activelowQ(masterRow)   && S.activelowQ(1);
        smidQ = S.hasmidQ && isfield(S,'IntmidQSub') && S.activemidQ(masterRow) && S.activemidQ(1);
        shighQ  = S.hashighQ  && isfield(S,'InthighQSub')  && S.activehighQ(masterRow)  && S.activehighQ(1);
        % Apply a merge factor only when that merge actually happens, exactly
        % as in buildSAXSForSample / buildFullForSample (e.g. a lowQ-only or
        % lowQ+highQ sample keeps its lowQ curve unscaled).
        if slowQ
            [qlowQ, IlowQ, ~] = getRebinnedOrSub(k, 'lowQ');
            mflowQ = 1; if smidQ, mflowQ = T.MergingScalingFactorlowQ(masterRow); end
            comps.qlowQ = qlowQ;
            comps.IlowQ = IlowQ * mflowQ;
        end
        if smidQ
            [qmidQ, ImidQ, ~] = getRebinnedOrSub(k, 'midQ');
            comps.qmidQ = qmidQ;
            comps.ImidQ = ImidQ;   % midQ is the intensity baseline, no MF
        end
        if shighQ
            [qhighQ, IhighQ, ~] = getRebinnedOrSub(k, 'highQ');
            mfhighQ = 1; if slowQ || smidQ, mfhighQ = T.MergingScalingFactorhighQ(masterRow); end
            comps.qhighQ = qhighQ;
            comps.IhighQ = IhighQ * mfhighQ;
        end
    end

    function T = getLiveMasterTable()
        % Returns the CURRENT master table from the live shared workspace.
        % Use this instead of @() S.Master_table (which captures a snapshot).
        T = S.Master_table;
    end



    function [qNew, INew] = onMergingFactorChanged(masterRowIdx, factorCol, newFactor)
        % Called from M-widget or table edit. Writes the new value, then
        % recomputes the merge in-place and pushes to the merged browser.
        %
        % When factorCol is a JoinPoint_* column, the corresponding merge
        % factor is reset to 0 so buildSAXSForSample / buildFullForSample
        % auto-recomputes it at the new join location.
        oldVal = S.Master_table.(factorCol)(masterRowIdx);
        if strcmp(factorCol, 'JoinPoint_SAXS') && newFactor == 0, newFactor = cfg.pointOfJoining_SAXS; end
        if strcmp(factorCol, 'JoinPoint_Full') && newFactor == 0, newFactor = cfg.pointOfJoining_Full; end
        S.Master_table.(factorCol)(masterRowIdx) = newFactor;
        k = masterRowIdx - 1;
        % Join-point awareness: reset the matching scale factor to 0 so
        % buildSAXSForSample triggers auto-recompute at the new join point.
        if strcmp(factorCol, 'JoinPoint_SAXS')
            S.Master_table.MergingScalingFactorlowQ(masterRowIdx) = 0;
        elseif strcmp(factorCol, 'JoinPoint_Full')
            S.Master_table.MergingScalingFactorhighQ(masterRowIdx) = 0;
        end
        rebuildMergedForSample(k);
        switch S.sampleType{k}
            case {'SAXS','lowQ','midQ'}, qNew = S.qSAXS(1:S.nptsSAXS(k),k); INew = S.IntSAXS(1:S.nptsSAXS(k),k);
            otherwise,                 qNew = S.qFull(1:S.nptsFull(k),k);  INew = S.IntFull(1:S.nptsFull(k),k);
        end
        pushToMergedBrowser(k);   % also push via registration (M-widget handles its own line too)
        refreshTableDisplay();
        saveTableToDisk();
        logMsg(sprintf('Row %d: %s  %.6g -> %.6g', masterRowIdx, factorCol, oldVal, newFactor));
        invalidateFromStep(6);
    end

    % ── Log ─────────────────────────────────────────────────────────

    function logMsg(msg)
        if isfield(S,'quietLog') && S.quietLog && ~startsWith(msg, {'WARNING','ERROR'})
            return   % routine step messages during an automatic recompute
        end
        ts   = datestr(now,'HH:MM:SS');
        line = sprintf('[%s] %s', ts, msg);
        fprintf('%s\n', line);
        if isvalid(logBox)
            items = logBox.String;
            if ischar(items), items = {items}; end
            items{end+1} = line;
            logBox.String = items;
            logBox.Value  = numel(items);
        end
    end

    function txt = dfText()
        if isempty(cfg.DataFolder), txt = 'Working folder: (not set)';
        else, txt = ['Working folder: ', cfg.DataFolder];
        end
    end

%% ════════════════════════════════════════════════════════════════════════
%%  Step implementations  (derived from Transmission_data_processing_basic.m)
%% ════════════════════════════════════════════════════════════════════════

    function step1_detectActivity()
        T = S.Master_table;
        colNames = T.Properties.VariableNames;
        if ismember('filename_lowQ',   colNames), S.activelowQ   = cellfun(@isActive, T.filename_lowQ);
        else,                                    S.activelowQ   = false(S.nSamples,1); end
        if ismember('filename_midQ', colNames), S.activemidQ = cellfun(@isActive, T.filename_midQ);
        else,                                    S.activemidQ = false(S.nSamples,1); end
        if ismember('filename_highQ',  colNames), S.activehighQ  = cellfun(@isActive, T.filename_highQ);
        else,                                    S.activehighQ  = false(S.nSamples,1); end
        S.haslowQ = any(S.activelowQ); S.hasmidQ = any(S.activemidQ); S.hashighQ = any(S.activehighQ);
        logMsg(sprintf('Detector activity: lowQ=%d, midQ=%d, highQ=%d samples.', ...
            sum(S.activelowQ), sum(S.activemidQ), sum(S.activehighQ)));
        anyW = false;
        for i = 2:S.nSamples
            nm = T.Sample_name{i};
            if S.activelowQ(i)   && ~S.activelowQ(1),   logMsg(sprintf('WARNING: %s: no lowQ background.', nm));   anyW = true; end
            if S.activemidQ(i) && ~S.activemidQ(1),  logMsg(sprintf('WARNING: %s: no midQ background.', nm)); anyW = true; end
            if S.activehighQ(i)  && ~S.activehighQ(1),   logMsg(sprintf('WARNING: %s: no highQ background.', nm));  anyW = true; end
        end
        if ~anyW, logMsg('All subtractions have a valid background.'); end
    end

    function step2_readData()
        if S.haslowQ
            first = find(S.activelowQ,1);
            pth = fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_lowQ{first},'.dat']);
            [tmp,~,~] = readDatChecked(pth, cfg.nHeaderLines, [], 'lowQ');
            S.nqlowQ = numel(tmp); [S.qUnitlowQ, unitFound] = detectQUnit(pth, cfg.nHeaderLines);
            if ~unitFound
                logMsg(sprintf(['WARNING: q unit not found in the column header of %s ' ...
                    '(line %d); assuming nm^-1 for all lowQ files.'], shortenPath(pth), cfg.nHeaderLines));
            end
            S.qlowQ = NaN(S.nqlowQ,S.nSamples); S.IntlowQ = NaN(S.nqlowQ,S.nSamples); S.dIntlowQ = NaN(S.nqlowQ,S.nSamples);
            for i = 1:S.nSamples
                if S.activelowQ(i)
                    [S.qlowQ(:,i),S.IntlowQ(:,i),S.dIntlowQ(:,i)] = readDatChecked(fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_lowQ{i},'.dat']),cfg.nHeaderLines,S.nqlowQ,'lowQ');
                end
            end
            if strcmp(S.qUnitlowQ,'A-1'), S.qlowQ = S.qlowQ * 10; end
        end
        if S.hasmidQ
            first = find(S.activemidQ,1);
            pth = fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_midQ{first},'.dat']);
            [tmp,~,~] = readDatChecked(pth, cfg.nHeaderLines, [], 'midQ');
            S.nqmidQ = numel(tmp); [S.qUnitmidQ, unitFound] = detectQUnit(pth, cfg.nHeaderLines);
            if ~unitFound
                logMsg(sprintf(['WARNING: q unit not found in the column header of %s ' ...
                    '(line %d); assuming nm^-1 for all midQ files.'], shortenPath(pth), cfg.nHeaderLines));
            end
            S.qmidQ = NaN(S.nqmidQ,S.nSamples); S.IntmidQ = NaN(S.nqmidQ,S.nSamples); S.dIntmidQ = NaN(S.nqmidQ,S.nSamples);
            for i = 1:S.nSamples
                if S.activemidQ(i)
                    [S.qmidQ(:,i),S.IntmidQ(:,i),S.dIntmidQ(:,i)] = readDatChecked(fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_midQ{i},'.dat']),cfg.nHeaderLines,S.nqmidQ,'midQ');
                end
            end
            if strcmp(S.qUnitmidQ,'A-1'), S.qmidQ = S.qmidQ * 10; end
        end
        if S.hashighQ
            first = find(S.activehighQ,1);
            pth = fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_highQ{first},'.dat']);
            [tmp,~,~] = readDatChecked(pth, cfg.nHeaderLines, [], 'highQ');
            S.nqhighQ = numel(tmp); [S.qUnithighQ, unitFound] = detectQUnit(pth, cfg.nHeaderLines);
            if ~unitFound
                logMsg(sprintf(['WARNING: q unit not found in the column header of %s ' ...
                    '(line %d); assuming nm^-1 for all highQ files.'], shortenPath(pth), cfg.nHeaderLines));
            end
            S.qhighQ = NaN(S.nqhighQ,S.nSamples); S.InthighQ = NaN(S.nqhighQ,S.nSamples); S.dInthighQ = NaN(S.nqhighQ,S.nSamples);
            for i = 1:S.nSamples
                if S.activehighQ(i)
                    [S.qhighQ(:,i),S.InthighQ(:,i),S.dInthighQ(:,i)] = readDatChecked(fullfile(cfg.DataFolder,cfg.iqSubfolder,[S.Master_table.filename_highQ{i},'.dat']),cfg.nHeaderLines,S.nqhighQ,'highQ');
                end
            end
            if strcmp(S.qUnithighQ,'A-1'), S.qhighQ = S.qhighQ * 10; end
        end
        % Read wavelength from header of first available .dat file.
        S.wavelength_nm = 0;
        if S.haslowQ && any(S.activelowQ)
            firstlowQ = find(S.activelowQ, 1);
            pth = fullfile(cfg.DataFolder, cfg.iqSubfolder, [S.Master_table.filename_lowQ{firstlowQ}, '.dat']);
            S.wavelength_nm = readWavelength(pth, cfg.nHeaderLines);
        end
        if S.wavelength_nm == 0 && S.hasmidQ && any(S.activemidQ)
            firstmidQ = find(S.activemidQ, 1);
            pth = fullfile(cfg.DataFolder, cfg.iqSubfolder, [S.Master_table.filename_midQ{firstmidQ}, '.dat']);
            S.wavelength_nm = readWavelength(pth, cfg.nHeaderLines);
        end
        if S.wavelength_nm == 0 && S.hashighQ && any(S.activehighQ)
            firsthighQ = find(S.activehighQ, 1);
            pth = fullfile(cfg.DataFolder, cfg.iqSubfolder, [S.Master_table.filename_highQ{firsthighQ}, '.dat']);
            S.wavelength_nm = readWavelength(pth, cfg.nHeaderLines);
        end
        fillBinNumbers();
        logMsg('Read 1D data complete.');
    end

    function step3_computeI0()
        T = S.Master_table;
        for i = 1:S.nSamples
            if S.haslowQ && S.activelowQ(i) && T.I0_lowQ(i) == 0
                T.I0_lowQ(i) = i0FromImage(T.filename_lowQ{i});
            end
            if S.hasmidQ && S.activemidQ(i) && T.I0_midQ(i) == 0
                T.I0_midQ(i) = i0FromImage(T.filename_midQ{i});
            end
            if S.hashighQ && S.activehighQ(i) && T.I0_highQ(i) == 0
                T.I0_highQ(i) = i0FromImage(T.filename_highQ{i});
            end
        end
        S.Master_table = T;
        logMsg('I0 computation complete.');
    end

    function I0 = i0FromImage(base)
        % Sum of the (2*halfbox+1)^2 pixel box around the beam centre read
        % from the .dat header (PONI + pixel size) of the same measurement.
        % When that is not possible, I0 stays 0 (with a warning) and the
        % subtraction uses SF without I0 correction, as documented.
        I0 = 0;
        datPath = fullfile(cfg.DataFolder, cfg.iqSubfolder, [base, '.dat']);
        imgPath = fullfile(cfg.DataFolder, cfg.imgSubfolder, [base, cfg.imgExt]);
        if ~exist(imgPath, 'file')
            logMsg(sprintf('WARNING: I0 for %s: image %s not found in %s - I0 left at 0 (SF used without I0 correction).', ...
                base, [base, cfg.imgExt], cfg.imgSubfolder));
            return
        end
        [p1, p2, pix] = readPONI(datPath, cfg.nHeaderLines);
        if isnan(p1) || isnan(p2)
            logMsg(sprintf('WARNING: I0 for %s: no "# PONI:" line in %s - I0 left at 0.', base, shortenPath(datPath)));
            return
        end
        img = double(imread(imgPath));
        BC  = [floor(p1/pix)+1, floor(p2/pix)+1];
        rr  = BC(1)-cfg.halfbox : BC(1)+cfg.halfbox;
        cc  = BC(2)-cfg.halfbox : BC(2)+cfg.halfbox;
        if rr(1) < 1 || cc(1) < 1 || rr(end) > size(img,1) || cc(end) > size(img,2)
            logMsg(sprintf(['WARNING: I0 for %s: the box around the beam centre (row %d, col %d) lies outside ' ...
                'the %dx%d image - check PONI / pixel size. I0 left at 0.'], ...
                base, BC(1), BC(2), size(img,1), size(img,2)));
            return
        end
        I0 = sum(img(rr, cc), 'all');
    end

    function nf = normFactor(t, th)
        % Combined normalisation factor: measurement time (s) x sample thickness (mm).
        % Zero / negative / NaN entries mean "not set" and fall back to 1
        % (previously clamped to 1e-12, which inflated intensities ~1e12x).
        if ~(t  > 0), t  = 1; end
        if ~(th > 0), th = 1; end
        nf = t * th;
    end

    function step4_subtractBackground()
        T = S.Master_table;
        if S.haslowQ
            S.IntlowQSub = NaN(S.nqlowQ,S.nCurves); S.dIntlowQSub = NaN(S.nqlowQ,S.nCurves);
            for i = 2:S.nSamples
                k = i-1;
                if S.activelowQ(i) && S.activelowQ(1)
                    f   = sfactor(T.I0_lowQ(i), T.I0_lowQ(1), T.SubtractionScalingFactorlowQ(i));
                    nf_s = normFactor(T.MeasurementTime_lowQ(i), T.SampleThickness_lowQ(i));
                    nf_b = normFactor(T.MeasurementTime_lowQ(1), T.SampleThickness_lowQ(1));
                    Is  = S.IntlowQ(:,i)  / nf_s;  dIs = S.dIntlowQ(:,i)  / nf_s;
                    Ib  = S.IntlowQ(:,1)  / nf_b;  dIb = S.dIntlowQ(:,1)  / nf_b;
                    S.IntlowQSub(:,k)  = Is  - f*Ib;
                    S.dIntlowQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
                end
            end
        end
        if S.hasmidQ
            S.IntmidQSub = NaN(S.nqmidQ,S.nCurves); S.dIntmidQSub = NaN(S.nqmidQ,S.nCurves);
            for i = 2:S.nSamples
                k = i-1;
                if S.activemidQ(i) && S.activemidQ(1)
                    f   = sfactor(T.I0_midQ(i), T.I0_midQ(1), T.SubtractionScalingFactormidQ(i));
                    nf_s = normFactor(T.MeasurementTime_midQ(i), T.SampleThickness_midQ(i));
                    nf_b = normFactor(T.MeasurementTime_midQ(1), T.SampleThickness_midQ(1));
                    Is  = S.IntmidQ(:,i) / nf_s;  dIs = S.dIntmidQ(:,i) / nf_s;
                    Ib  = S.IntmidQ(:,1) / nf_b;  dIb = S.dIntmidQ(:,1) / nf_b;
                    S.IntmidQSub(:,k)  = Is  - f*Ib;
                    S.dIntmidQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
                end
            end
        end
        if S.hashighQ
            S.InthighQSub = NaN(S.nqhighQ,S.nCurves); S.dInthighQSub = NaN(S.nqhighQ,S.nCurves);
            for i = 2:S.nSamples
                k = i-1;
                if S.activehighQ(i) && S.activehighQ(1)
                    f   = sfactor(T.I0_highQ(i), T.I0_highQ(1), T.SubtractionScalingFactorhighQ(i));
                    nf_s = normFactor(T.MeasurementTime_highQ(i), T.SampleThickness_highQ(i));
                    nf_b = normFactor(T.MeasurementTime_highQ(1), T.SampleThickness_highQ(1));
                    Is  = S.InthighQ(:,i)  / nf_s;  dIs = S.dInthighQ(:,i)  / nf_s;
                    Ib  = S.InthighQ(:,1)  / nf_b;  dIb = S.dInthighQ(:,1)  / nf_b;
                    S.InthighQSub(:,k)  = Is  - f*Ib;
                    S.dInthighQSub(:,k) = sqrt(dIs.^2 + (f*dIb).^2);
                end
            end
        end
        logMsg('Background subtraction complete.');
    end

    function [q_rb, I_rb, dI_rb] = rebin_smooth_Iq_func(q, I, dI, Nbins, SmoothWindow, LogBins)
        % Rebin q/I/dI then optionally smooth.
        % Rebinning only when 0 < Nbins < number of valid points (the
        % default BinNumber = file point count keeps the original grid).
        % SmoothWindow < 2 → no smoothing.
        % LogBins=true → log-spaced bin edges; false (default) → linear.
        if nargin < 6, LogBins = false; end
        q = q(:); I = I(:); dI = dI(:);
        valid = isfinite(q) & isfinite(I) & q > 0;
        q = q(valid); I = I(valid); dI = dI(valid);
        [q, idx] = sort(q); I = I(idx); dI = dI(idx);

        if Nbins > 0 && Nbins < numel(q)
            if LogBins
                q_edges = logspace(log10(min(q)), log10(max(q)), Nbins+1);
            else
                q_edges = linspace(min(q), max(q), Nbins+1);
            end
            q_rb  = zeros(Nbins,1); I_rb  = zeros(Nbins,1); dI_rb = zeros(Nbins,1);
            for bi = 1:Nbins
                mask = q >= q_edges(bi) & q < q_edges(bi+1);
                if bi == Nbins
                    mask = q >= q_edges(bi) & q <= q_edges(bi+1);
                end
                if any(mask)
                    q_rb(bi)  = mean(q(mask));
                    I_rb(bi)  = mean(I(mask));
                    n_pts = sum(mask);
                    dI_rb(bi) = sqrt(sum(dI(mask).^2)) / n_pts;
                else
                    q_rb(bi)  = (q_edges(bi)+q_edges(bi+1))/2;
                    I_rb(bi)  = NaN;
                    dI_rb(bi) = NaN;
                end
            end
        else
            q_rb = q; I_rb = I; dI_rb = dI;
        end

        % Fill empty bins with spline interpolation (log binning only).
        % Empty bins arise when log bin widths are narrower than the data
        % point spacing, typically at the low-q end of linearly-sampled data.
        valid = isfinite(I_rb) & isfinite(q_rb);
        if LogBins && any(~valid) && sum(valid) >= 4
            q_valid  = q_rb(valid);
            I_valid  = I_rb(valid);
            dI_valid = dI_rb(valid);
            q_empty  = q_rb(~valid);
            % Interpolate only within the valid q range; leave extrapolated
            % bins outside as NaN so they are stripped below.
            in_range = q_empty >= min(q_valid) & q_empty <= max(q_valid);
            if any(in_range)
                q_fill  = q_empty(in_range);
                I_fill  = interp1(q_valid, I_valid,  q_fill, 'spline');
                dI_fill = interp1(q_valid, dI_valid, q_fill, 'spline');
                dI_fill = max(dI_fill, 0);  % spline can undershoot into negative
                idx_fill = find(~valid);
                idx_fill = idx_fill(in_range);
                I_rb(idx_fill)  = I_fill;
                dI_rb(idx_fill) = dI_fill;
            end
        end

        if SmoothWindow >= 2
            I_rb  = movmean(I_rb,  SmoothWindow, 'omitnan');
            dI_rb = movmean(dI_rb, SmoothWindow, 'omitnan');
        end

        % Strip any residual NaN bins (empty edge bins outside the valid
        % range that were not filled by interpolation).
        keep  = isfinite(q_rb) & isfinite(I_rb);
        q_rb  = q_rb(keep);
        I_rb  = I_rb(keep);
        dI_rb = dI_rb(keep);
    end

    function initRebCells()
        % Allocate empty cell arrays for rebinned data storage.
        for fn = {'qlowQRebCell','IntlowQRebCell','dIntlowQRebCell', ...
                  'qmidQRebCell','IntmidQRebCell','dIntmidQRebCell', ...
                  'qhighQRebCell','InthighQRebCell','dInthighQRebCell'}
            S.(fn{1}) = cell(S.nCurves,1);
        end
    end

    function rebinSmoothSample(k, det)
        % Rebin + smooth the subtracted curve for sample k, detector det.
        % Safe to call even if initRebCells() has not been called yet.
        if ~isfield(S,'qlowQRebCell'), initRebCells(); end
        i = k+1;
        T = S.Master_table;
        switch det
            case 'lowQ'
                if ~S.haslowQ || ~S.activelowQ(i) || ~S.activelowQ(1), return; end
                nb = safeCol(T,'BinNumberlowQ',i,0);
                sw = safeCol(T,'SmoothWindow_lowQ',i,0);
                lb = binIsLog(T,'BinninglowQ',i);
                if ~rebinRequested(nb, i, 'lowQ') && sw < 2
                    S.qlowQRebCell{k} = []; S.IntlowQRebCell{k} = []; S.dIntlowQRebCell{k} = [];
                    return;
                end
                q  = S.qlowQ(:,i); I = S.IntlowQSub(:,k); dI = S.dIntlowQSub(:,k);
                [qr,Ir,dIr] = rebin_smooth_Iq_func(q,I,dI,nb,sw,lb);
                S.qlowQRebCell{k}    = qr;
                S.IntlowQRebCell{k}  = Ir;
                S.dIntlowQRebCell{k} = dIr;
            case 'midQ'
                if ~S.hasmidQ || ~S.activemidQ(i) || ~S.activemidQ(1), return; end
                nb = safeCol(T,'BinNumbermidQ',i,0);
                sw = safeCol(T,'SmoothWindow_midQ',i,0);
                lb = binIsLog(T,'BinningmidQ',i);
                if ~rebinRequested(nb, i, 'midQ') && sw < 2
                    S.qmidQRebCell{k} = []; S.IntmidQRebCell{k} = []; S.dIntmidQRebCell{k} = [];
                    return;
                end
                q  = S.qmidQ(:,i); I = S.IntmidQSub(:,k); dI = S.dIntmidQSub(:,k);
                [qr,Ir,dIr] = rebin_smooth_Iq_func(q,I,dI,nb,sw,lb);
                S.qmidQRebCell{k}    = qr;
                S.IntmidQRebCell{k}  = Ir;
                S.dIntmidQRebCell{k} = dIr;
            case 'highQ'
                if ~S.hashighQ || ~S.activehighQ(i) || ~S.activehighQ(1), return; end
                nb = safeCol(T,'BinNumberhighQ',i,0);
                sw = safeCol(T,'SmoothWindow_highQ',i,0);
                lb = binIsLog(T,'BinninghighQ',i);
                if ~rebinRequested(nb, i, 'highQ') && sw < 2
                    S.qhighQRebCell{k} = []; S.InthighQRebCell{k} = []; S.dInthighQRebCell{k} = [];
                    return;
                end
                q  = S.qhighQ(:,i); I = S.InthighQSub(:,k); dI = S.dInthighQSub(:,k);
                [qr,Ir,dIr] = rebin_smooth_Iq_func(q,I,dI,nb,sw,lb);
                S.qhighQRebCell{k}    = qr;
                S.InthighQRebCell{k}  = Ir;
                S.dInthighQRebCell{k} = dIr;
            otherwise, return
        end
    end

    function tf = binIsLog(T, col, row)
        % true for 'log' binning; false (linear, the default) when the
        % column is missing
        tf = false;
        if ismember(col, T.Properties.VariableNames)
            tf = ~strcmp(normBinning(T.(col){row}), 'linear');
        end
    end

    function n = filePointCount(row, det)
        % Number of data points in the .dat file of master-table row `row`
        % for detector det ('lowQ','midQ','highQ'); 0 when not read yet.
        n = 0;
        fld = ['q', det];
        if isfield(S, fld) && ~isempty(S.(fld)) && row <= size(S.(fld), 2)
            n = sum(isfinite(S.(fld)(:, row)));
        end
    end

    function tf = rebinRequested(nb, row, det)
        % Rebinning is done only for 0 < BinNumber < points in the file;
        % BinNumber = point count (the default) means "keep the original grid".
        npts = filePointCount(row, det);
        tf = nb > 0 && (npts == 0 || nb < npts);
    end

    function fillBinNumbers()
        % BinNumber = 0 means "not set": replace it by the number of points
        % in the row's .dat file, so the table shows the effective value.
        dets = {'lowQ','midQ','highQ'};
        hasD = [S.haslowQ, S.hasmidQ, S.hashighQ];
        actD = {S.activelowQ, S.activemidQ, S.activehighQ};
        nFilled = 0;
        for d = 1:3
            if ~hasD(d), continue; end
            col = ['BinNumber', dets{d}];
            for i = 1:S.nSamples
                if ~actD{d}(i), continue; end
                v = S.Master_table.(col)(i);
                if isnan(v) || v <= 0
                    S.Master_table.(col)(i) = filePointCount(i, dets{d});
                    nFilled = nFilled + 1;
                end
            end
        end
        if nFilled > 0
            logMsg(sprintf('BinNumber set to the file''s point count for %d entr%s (no rebinning).', ...
                nFilled, iif(nFilled == 1, 'y', 'ies')));
        end
    end

    function v = safeCol(T, col, row, default)
        % Read a table column safely — returns default if column is missing.
        if ismember(col, T.Properties.VariableNames)
            v = T.(col)(row);
        else
            v = default;
        end
    end

    function step4b_rebinSmooth()
        % Rebin and smooth all subtracted curves (runs after step4).
        initRebCells();
        for k = 1:S.nCurves
            rebinSmoothSample(k,'lowQ');
            rebinSmoothSample(k,'midQ');
            rebinSmoothSample(k,'highQ');
        end
        logMsg('Rebinning / smoothing complete.');
    end

    function [q_use, I_use, dI_use] = getRebinnedOrSub(k, det)
        % Return rebinned data if it exists, else fall back to subtracted.
        % Returns empty arrays when detector data is unavailable.
        q_use = []; I_use = []; dI_use = [];
        i = k+1;
        switch det
            case 'lowQ'
                if ~S.haslowQ || ~isfield(S,'IntlowQSub'), return; end
                if isfield(S,'qlowQRebCell') && k<=numel(S.qlowQRebCell) && ~isempty(S.qlowQRebCell{k})
                    q_use = S.qlowQRebCell{k}; I_use = S.IntlowQRebCell{k}; dI_use = S.dIntlowQRebCell{k};
                else
                    q_use = S.qlowQ(:,i); I_use = S.IntlowQSub(:,k); dI_use = S.dIntlowQSub(:,k);
                end
            case 'midQ'
                if ~S.hasmidQ || ~isfield(S,'IntmidQSub'), return; end
                if isfield(S,'qmidQRebCell') && k<=numel(S.qmidQRebCell) && ~isempty(S.qmidQRebCell{k})
                    q_use = S.qmidQRebCell{k}; I_use = S.IntmidQRebCell{k}; dI_use = S.dIntmidQRebCell{k};
                else
                    q_use = S.qmidQ(:,i); I_use = S.IntmidQSub(:,k); dI_use = S.dIntmidQSub(:,k);
                end
            case 'highQ'
                if ~S.hashighQ || ~isfield(S,'InthighQSub'), return; end
                if isfield(S,'qhighQRebCell') && k<=numel(S.qhighQRebCell) && ~isempty(S.qhighQRebCell{k})
                    q_use = S.qhighQRebCell{k}; I_use = S.InthighQRebCell{k}; dI_use = S.dInthighQRebCell{k};
                else
                    q_use = S.qhighQ(:,i); I_use = S.InthighQSub(:,k); dI_use = S.dInthighQSub(:,k);
                end
        end
    end

    function buildSAXSForSample(k)
        i = k+1;
        slowQ   = S.haslowQ   && S.activelowQ(i)   && S.activelowQ(1);
        smidQ = S.hasmidQ && S.activemidQ(i) && S.activemidQ(1);
        S.slowQArr(k) = slowQ; S.smidQArr(k) = smidQ;

        jpSAXS = S.Master_table.JoinPoint_SAXS(i);
        if jpSAXS == 0, jpSAXS = cfg.pointOfJoining_SAXS; end

        % Use rebinned data if available, else fall back to subtracted
        qlowQ = []; IlowQ = []; dIlowQ = [];
        qmidQ = []; ImidQ = []; dImidQ = [];
        if slowQ,   [qlowQ,  IlowQ,  dIlowQ]  = getRebinnedOrSub(k,'lowQ');   end
        if smidQ, [qmidQ, ImidQ, dImidQ] = getRebinnedOrSub(k,'midQ'); end

        if slowQ && smidQ
            idxlowQ = find(qlowQ  < jpSAXS, 1, 'last');
            idxmidQ = find(qmidQ > jpSAXS, 1, 'first');
            if isempty(idxlowQ) || isempty(idxmidQ)
                error('%s: SAXS join point %.4g nm^-1 lies outside the lowQ / midQ q-ranges.', ...
                    S.Master_table.Sample_name{i}, jpSAXS);
            end
            if S.Master_table.MergingScalingFactorlowQ(i) == 0
                winlowQ = max(1,idxlowQ-10):min(numel(qlowQ),idxlowQ+10);
                winmidQ = max(1,idxmidQ-10):min(numel(qmidQ),idxmidQ+10);
                qlowQw = qlowQ(winlowQ); IlowQw = IlowQ(winlowQ);
                qmidQw = qmidQ(winmidQ); ImidQw = ImidQ(winmidQ);
                q_lo = max(min(qlowQw),min(qmidQw)); q_hi = min(max(qlowQw),max(qmidQw));
                if q_hi > q_lo
                    qc = sort(unique([qlowQw(qlowQw>=q_lo & qlowQw<=q_hi); qmidQw(qmidQw>=q_lo & qmidQw<=q_hi)]));
                    IlowQ_c  = interp1(qlowQw, IlowQw, qc, 'spline');
                    ImidQ_c = interp1(qmidQw, ImidQw, qc, 'spline');
                    r = ImidQ_c ./ IlowQ_c; r = r(r>0 & isfinite(r));
                    if isempty(r)
                        logMsg(sprintf('WARNING: %s: no positive lowQ/midQ ratio near %.4g nm^-1 - MFlowQ set to 1, check it.', ...
                            S.Master_table.Sample_name{i}, jpSAXS));
                        r = 1;
                    end
                    S.Master_table.MergingScalingFactorlowQ(i) = mean(r);
                else
                    logMsg(sprintf('WARNING: %s: lowQ and midQ do not overlap near %.4g nm^-1 - MFlowQ extrapolated, check it.', ...
                        S.Master_table.Sample_name{i}, jpSAXS));
                    IlowQ_jp  = interp1(qlowQw, IlowQw, jpSAXS, 'spline','extrap');
                    ImidQ_jp = interp1(qmidQw, ImidQw, jpSAXS, 'spline','extrap');
                    S.Master_table.MergingScalingFactorlowQ(i) = ImidQ_jp / IlowQ_jp;
                end
            end
            sflowQ = S.Master_table.MergingScalingFactorlowQ(i);
            nlowQ = idxlowQ; nmidQ = numel(qmidQ)-idxmidQ+1; n = nlowQ+nmidQ;
            S.nptsSAXS(k) = n;
            S.qSAXS(1:n,k)    = [qlowQ(1:nlowQ);        qmidQ(idxmidQ:end)];
            S.IntSAXS(1:n,k)  = [IlowQ(1:nlowQ)*sflowQ;   ImidQ(idxmidQ:end)];
            S.dIntSAXS(1:n,k) = [dIlowQ(1:nlowQ)*sflowQ;  dImidQ(idxmidQ:end)];
        elseif slowQ
            n = numel(qlowQ); S.nptsSAXS(k) = n;
            S.qSAXS(1:n,k)    = qlowQ;
            S.IntSAXS(1:n,k)  = IlowQ;
            S.dIntSAXS(1:n,k) = dIlowQ;
        elseif smidQ
            n = numel(qmidQ); S.nptsSAXS(k) = n;
            S.qSAXS(1:n,k)    = qmidQ;
            S.IntSAXS(1:n,k)  = ImidQ;
            S.dIntSAXS(1:n,k) = dImidQ;
        else
            S.nptsSAXS(k) = 0;
        end
    end

    function buildFullForSample(k)
        i = k+1;
        shighQ = S.hashighQ && S.activehighQ(i) && S.activehighQ(1);
        S.shighQArr(k) = shighQ;
        if S.nptsSAXS(k) > 0 && shighQ
            nS = S.nptsSAXS(k);
            qS = S.qSAXS(1:nS,k); IS = S.IntSAXS(1:nS,k); dIS = S.dIntSAXS(1:nS,k);

            % Per-sample join point (0 = use global cfg value)
            jpFull = S.Master_table.JoinPoint_Full(i);
            if jpFull == 0, jpFull = cfg.pointOfJoining_Full; end

            [qhighQ, IhighQ, dIhighQ] = getRebinnedOrSub(k,'highQ');
            idxSAXS = find(qS    < jpFull, 1, 'last');
            idxhighQ    = find(qhighQ > jpFull, 1, 'first');
            if isempty(idxSAXS) || isempty(idxhighQ)
                error('%s: Full join point %.4g nm^-1 lies outside the SAXS / highQ q-ranges.', ...
                    S.Master_table.Sample_name{i}, jpFull);
            end
            if S.Master_table.MergingScalingFactorhighQ(i) == 0
                winS = max(1,idxSAXS-10):min(nS,idxSAXS+10);
                winhighQ = max(1,idxhighQ-10):min(numel(qhighQ),idxhighQ+10);
                qSw = qS(winS); ISw = IS(winS);
                qhighQw = qhighQ(winhighQ); IhighQw = IhighQ(winhighQ);
                q_lo = max(min(qSw),min(qhighQw)); q_hi = min(max(qSw),max(qhighQw));
                if q_hi > q_lo
                    qc = sort(unique([qSw(qSw>=q_lo & qSw<=q_hi); qhighQw(qhighQw>=q_lo & qhighQw<=q_hi)]));
                    IS_c = interp1(qSw, ISw, qc, 'spline');
                    IhighQ_c = interp1(qhighQw, IhighQw, qc, 'spline');
                    r = IS_c ./ IhighQ_c; r = r(r>0 & isfinite(r));
                    if isempty(r)
                        logMsg(sprintf('WARNING: %s: no positive SAXS/highQ ratio near %.4g nm^-1 - MFhighQ set to 1, check it.', ...
                            S.Master_table.Sample_name{i}, jpFull));
                        r = 1;
                    end
                    S.Master_table.MergingScalingFactorhighQ(i) = mean(r);
                else
                    logMsg(sprintf('WARNING: %s: SAXS and highQ do not overlap near %.4g nm^-1 - MFhighQ extrapolated, check it.', ...
                        S.Master_table.Sample_name{i}, jpFull));
                    ISv = interp1(qSw, ISw, jpFull, 'spline','extrap');
                    IhighQv = interp1(qhighQw, IhighQw, jpFull, 'spline','extrap');
                    S.Master_table.MergingScalingFactorhighQ(i) = ISv / IhighQv;
                end
            end
            sfhighQ = S.Master_table.MergingScalingFactorhighQ(i);
            nhighQ  = numel(qhighQ)-idxhighQ+1; n = idxSAXS+nhighQ; S.nptsFull(k) = n;
            S.qFull(1:n,k)    = [qS(1:idxSAXS);          qhighQ(idxhighQ:end)];
            S.IntFull(1:n,k)  = [IS(1:idxSAXS);           IhighQ(idxhighQ:end)*sfhighQ];
            S.dIntFull(1:n,k) = [dIS(1:idxSAXS);          dIhighQ(idxhighQ:end)*sfhighQ];
        elseif shighQ
            [qhighQ, IhighQ, dIhighQ] = getRebinnedOrSub(k,'highQ');
            n = numel(qhighQ); S.nptsFull(k) = n;
            S.qFull(1:n,k)    = qhighQ;
            S.IntFull(1:n,k)  = IhighQ;
            S.dIntFull(1:n,k) = dIhighQ;
        else
            S.nptsFull(k) = 0;
        end
    end
    function step5_buildMerged()
        S.slowQArr = false(1,S.nCurves); S.smidQArr = false(1,S.nCurves); S.shighQArr = false(1,S.nCurves);
        if S.haslowQ || S.hasmidQ
            maxL = 0;
            if S.haslowQ,   maxL = maxL + S.nqlowQ; end
            if S.hasmidQ, maxL = maxL + S.nqmidQ; end
            S.qSAXS = NaN(maxL,S.nCurves); S.IntSAXS = NaN(maxL,S.nCurves);
            S.dIntSAXS = NaN(maxL,S.nCurves); S.nptsSAXS = zeros(1,S.nCurves);
            for k = 1:S.nCurves, buildSAXSForSample(k); end
        else
            S.qSAXS = zeros(0,S.nCurves); S.IntSAXS = zeros(0,S.nCurves);
            S.dIntSAXS = zeros(0,S.nCurves); S.nptsSAXS = zeros(1,S.nCurves);
        end
        if S.hashighQ && (S.haslowQ || S.hasmidQ)
            maxL = size(S.qSAXS,1) + S.nqhighQ;
            S.qFull = NaN(maxL,S.nCurves); S.IntFull = NaN(maxL,S.nCurves);
            S.dIntFull = NaN(maxL,S.nCurves); S.nptsFull = zeros(1,S.nCurves);
            for k = 1:S.nCurves, buildFullForSample(k); end
        elseif S.hashighQ
            % highQ-only: build qFull directly from highQ data (no SAXS to merge with)
            S.qFull = NaN(S.nqhighQ,S.nCurves); S.IntFull = NaN(S.nqhighQ,S.nCurves);
            S.dIntFull = NaN(S.nqhighQ,S.nCurves); S.nptsFull = zeros(1,S.nCurves);
            for k = 1:S.nCurves, buildFullForSample(k); end
        else
            % no highQ data: no Full curves (drop arrays of an earlier run)
            flds = {'qFull','IntFull','dIntFull'};
            S = rmfield(S, flds(isfield(S, flds)));
            S.nptsFull = zeros(1,S.nCurves);
        end
        S.sampleType = repmat({'none'},1,S.nCurves);
        for k = 1:S.nCurves
            if     S.slowQArr(k) && S.smidQArr(k) && S.shighQArr(k), S.sampleType{k} = 'full';
            elseif S.slowQArr(k) && S.smidQArr(k),                  S.sampleType{k} = 'SAXS';
            elseif S.smidQArr(k) && S.shighQArr(k),                 S.sampleType{k} = 'large_angle';
            elseif S.slowQArr(k) && S.shighQArr(k),                   S.sampleType{k} = 'lowQ_highQ';
            elseif S.slowQArr(k),                                    S.sampleType{k} = 'lowQ';
            elseif S.smidQArr(k),                                  S.sampleType{k} = 'midQ';
            elseif S.shighQArr(k),                                   S.sampleType{k} = 'highQ';
            end
            logMsg(sprintf('  %s -> %s', S.Master_table.Sample_name{k+1}, S.sampleType{k}));
        end
        % Auto-computed merge factors are now in S.Master_table - show them
        refreshTableDisplay(); saveTableToDisk();
        logMsg('Merged curve build complete.');
    end

    function s = detectorLabel(suffix)
        % Detector keys are also the display names (lowQ / midQ / highQ).
        s = suffix;
    end

end % CurveBuilderGUI

%% ════════════════════════════════════════════════════════════════════════
%%  File-scope helpers
%% ════════════════════════════════════════════════════════════════════════

function st = freshState(Master_table, nSamples, nCurves)
    if nargin < 1, Master_table = table(); end
    if nargin < 2, nSamples = 0; end
    if nargin < 3, nCurves  = 0; end
    st.Master_table  = Master_table;
    st.nSamples      = nSamples;
    st.nCurves       = nCurves;
    st.dataProcessed = false;
    % Detector presence / activity (set properly by step1_detectActivity)
    st.haslowQ    = false;  st.hasmidQ  = false;  st.hashighQ   = false;
    n = max(1, nSamples);
    st.activelowQ   = false(n,1);
    st.activemidQ = false(n,1);
    st.activehighQ  = false(n,1);
    % q-point counts per detector (set by step2 from the first active file)
    st.nqlowQ  = 0;  st.nqmidQ  = 0;  st.nqhighQ   = 0;
    % Per-sample build flags / point counts (allocated by step5_buildMerged)
    nc = max(1, nCurves);
    st.slowQArr   = false(1,nc);
    st.smidQArr = false(1,nc);
    st.shighQArr  = false(1,nc);
    st.nptsSAXS = zeros(1,nc);
    st.nptsFull = zeros(1,nc);
    st.wavelength_nm = 0;     % set by step2_readData from the .dat header
    st.browsers  = {};        % open curve browsers (see registerBrowser)
    st.tableGen  = 0;         % bumped when open browsers no longer match the table
    st.quietLog  = false;     % suppress routine step messages during recomputes
    st.rawStale  = false;     % file names / data settings changed since Process Data
end

function choice = pickDetector(titleStr)
    [idx, ok] = listdlg('PromptString',titleStr,'SelectionMode','single', ...
        'ListString',{'lowQ','midQ','highQ'},'ListSize',[200 100]);
    if ~ok, choice = ''; return; end
    opts = {'lowQ','midQ','highQ'}; choice = opts{idx};
end

function s = shortenPath(p)
    if isempty(p), s = '(unsaved)'; return; end
    [~,name,ext] = fileparts(p); s = [name,ext];
end

function tf = isActive(str)
    s = strtrim(str); tf = ~isempty(s) && ~strcmp(s,'-');
end

function v = iif(cond, a, b)
    if cond, v = a; else, v = b; end
end

function [q, I, dI] = readDat(filepath, nHdr)
    D = readmatrix(filepath,'NumHeaderLines',nHdr);
    q = D(:,1); I = D(:,2);
    if size(D,2) >= 3, dI = D(:,3); else, dI = zeros(size(q)); end
end

function [unit, found] = detectQUnit(filepath, nHdr)
% q unit from the column-header line (the last header line). found = false
% when that line names no q unit (some pyFAI versions write a broken
% '#{str(dim1_unit):14s} ...' line); nm^-1 is then assumed.
    unit = 'nm-1'; found = false; line = '';
    fid = fopen(filepath,'r');
    if fid < 0, return; end
    for ln = 1:nHdr, line = fgetl(fid); if ~ischar(line), break; end; end
    fclose(fid);
    if ~ischar(line), return; end
    if contains(line,'q_A','IgnoreCase',true) || contains(line,'q_Angstrom','IgnoreCase',true)
        unit = 'A-1'; found = true;
    elseif contains(line,'q_nm','IgnoreCase',true)
        found = true;
    end
end

function [q, I, dI] = readDatChecked(filepath, nHdr, nExpected, det)
% readDat plus a clear message when the file is missing or has a different
% number of points than the first file of the same detector (nExpected;
% [] = no check).
    if ~exist(filepath, 'file')
        error('%s file not found: %s', det, filepath);
    end
    [q, I, dI] = readDat(filepath, nHdr);
    if ~isempty(nExpected) && numel(q) ~= nExpected
        error(['%s has %d data points, but the first %s file has %d. All files of one detector ' ...
            'must have the same q grid (check the integration or the header-line count).'], ...
            shortenPath(filepath), numel(q), det, nExpected);
    end
end

function [poni1, poni2, pixel_size] = readPONI(filepath, nHdr)
    pixel_size = 172e-6; poni1 = NaN; poni2 = NaN;
    fid = fopen(filepath,'r');
    if fid < 0, return; end
    for ln = 1:nHdr
        line = fgetl(fid);
        if ~ischar(line), break; end
        if contains(line, 'PONI:')
            tok = regexp(line,'PONI:\s*([\d.eE+\-]+),\s*([\d.eE+\-]+)','tokens','once');
            if ~isempty(tok), poni1 = str2double(tok{1}); poni2 = str2double(tok{2}); end
        end
        if contains(line,'PixelSize')
            % pyFAI writes either "PixelSize= 172µm, 172µm" or
            % "PixelSize= 6.800e-05, 6.800e-05 m" depending on version.
            tok = regexp(line,'PixelSize=\s*([\d.eE+\-]+)\s*(µm|um)?','tokens','once');
            if ~isempty(tok)
                v = str2double(tok{1});
                if numel(tok) >= 2 && ~isempty(tok{2})
                    pixel_size = v * 1e-6;          % value given in micrometres
                elseif v < 1e-2
                    pixel_size = v;                 % value given in metres
                else
                    pixel_size = v * 1e-6;          % bare number: assume micrometres
                end
            end
        end
    end
    fclose(fid);
end

function lambda_nm = readWavelength(filepath, nHdr)
% Read wavelength (in nm) from the pyFAI-style .dat header.
% Returns 0 if not found or file cannot be opened.
    lambda_nm = 0;
    fid = fopen(filepath, 'r');
    if fid < 0, return; end
    for ln = 1:nHdr
        line = fgetl(fid);
        if ischar(line) && contains(line, 'Wavelength')
            tok = regexp(line, 'Wavelength:\s*([\d.eE+\-]+)', 'tokens');
            if ~isempty(tok)
                lambda_m  = str2double(tok{1}{1});   % value is in metres
                lambda_nm = lambda_m * 1e9;           % convert m → nm
            end
        end
    end
    fclose(fid);
end

function writeRebinnedDat(filepath, qCols, ICols, dICols, colNames)
% Write rebinned/smoothed subtracted data. Each sample gets its own
% q_Name  Name  Name_error trio. No shared leading q column.
    fid = fopen(filepath, 'w');
    if fid < 0, error('Cannot open file: %s', filepath); end
    % Header row — no leading q_label
    first = true;
    for si = 1:numel(colNames)
        nm = colNames{si};
        if ~first, fprintf(fid, '\t'); end
        fprintf(fid, '%s\t%s\t%s_error', ['q_' nm], nm, nm);
        first = false;
    end
    fprintf(fid, '\n');
    % Data rows
    nMax = max(cellfun(@numel, qCols));
    for ri = 1:nMax
        first = true;
        for si = 1:numel(qCols)
            if ~first, fprintf(fid, '\t'); end
            if ri <= numel(qCols{si})
                fprintf(fid, '%.6e\t%.6e\t%.6e', ...
                    qCols{si}(ri), ICols{si}(ri), dICols{si}(ri));
            else
                fprintf(fid, 'NaN\tNaN\tNaN');
            end
            first = false;
        end
        fprintf(fid, '\n');
    end
    fclose(fid);
end

function writeDat(fname, q, IntMatrix, dIntMatrix, colNames, qLabel, forcePerSample)
% Writes a tab-separated .dat file.
% q can be:
%   - a column vector (shared q for all samples) -> one q column, then I, dI per sample
%   - a matrix (nRows x nSamples)               -> per-sample q: q_s1 I_s1 dI_s1 q_s2 I_s2 dI_s2 ...
% forcePerSample = true keeps the per-sample layout even for a single sample.
    if nargin < 7, forcePerSample = false; end
    nCols = numel(colNames);
    perSampleQ = forcePerSample || (size(q,2) > 1);
    fid = fopen(fname,'w');
    if fid < 0, error('Cannot open file: %s', fname); end
    % Header
    if perSampleQ
        for j = 1:nCols
            if j > 1, fprintf(fid,'\t'); end
            fprintf(fid,'q_%s\t%s\t%s_error', colNames{j}, colNames{j}, colNames{j});
        end
    else
        fprintf(fid,'%s', qLabel);
        for j = 1:nCols
            fprintf(fid,'\t%s\t%s_error', colNames{j}, colNames{j});
        end
    end
    fprintf(fid,'\n');
    % Data rows
    nRows = size(IntMatrix,1);
    for r = 1:nRows
        if perSampleQ
            for c = 1:nCols
                if c > 1, fprintf(fid,'\t'); end
                fprintf(fid,'%.6e\t%.6e\t%.6e', q(r,c), IntMatrix(r,c), dIntMatrix(r,c));
            end
        else
            fprintf(fid,'%.6e', q(r));
            for c = 1:nCols
                fprintf(fid,'\t%.6e\t%.6e', IntMatrix(r,c), dIntMatrix(r,c));
            end
        end
        fprintf(fid,'\n');
    end
    fclose(fid);
end
