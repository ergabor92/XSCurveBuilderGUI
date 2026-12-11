function settings = ProcessingSettingsDialog(settings)
%PROCESSINGSETTINGSDIALOG  Modal settings popup for the pipeline.
%version 1.6
%   NOTE: masterTableFile is managed by Load/Save in the main GUI, not here.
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
if nargin < 1 || isempty(settings), settings = defaultSettings(); end
result = settings;

% ── Layout constants ────────────────────────────────────────────────────────
% All positions are [x, y, w, h] in normalised units (0=bottom, 1=top).
% Window: 700 x 800 px.  RH=0.060 (48px), gap=0.015 between rows.
% Browse buttons are 10% narrower than original (BW=0.17 not 0.19).
% Note text after join points removed (covered in manual).

LX  = 0.03;   % label left x
LW  = 0.43;   % label width
EX  = 0.47;   % edit / control left x
ES  = 0.22;   % small edit width (numeric)
EL  = 0.50;   % long edit width (text)
EWb = 0.30;   % edit width when Browse button is present
BX  = 0.81;   % Browse button x
BW  = 0.17;   % Browse button width (10% smaller than old 0.19)
RH  = 0.060;  % standard row height (48 px in 800 px window)

Y1   = 0.926;  % DataFolder        top=0.986  margin=14px ✓
Y2   = 0.851;  % exportFolder      gap=0.015 ✓
Y3   = 0.776;  % outputQUnit       gap=0.015 ✓
SP1  = 0.751;  % separator 1 h=0.009  gap above/below=0.016 ✓
Y4   = 0.675;  % nHeaderLines      gap=0.016 ✓
Y5   = 0.600;  % joinSAXS          gap=0.015 ✓
Y6   = 0.525;  % joinFull          gap=0.015 ✓
SP2  = 0.500;  % separator 2 h=0.009  gap below Y6=0.016 ✓
Y8   = 0.424;  % imgSubfolder      gap=0.016 ✓
Y9   = 0.349;  % iqSubfolder       gap=0.015 ✓
Yauto= 0.274;  % auto-detect       gap=0.015 ✓
Y10  = 0.199;  % halfbox + imgExt  gap=0.015 ✓
VM   = 0.149;  % validation h=0.035  gap=0.015 ✓
YB   = 0.069;  % buttons  h=0.065  gap=0.015 ✓ bottom margin=10px ✓

fig = figure('Name','Pipeline Settings','NumberTitle','off', ...
    'MenuBar','none','ToolBar','none','Position',[250 100 700 800], ...
    'WindowStyle','modal','Resize','off');

% helper: bold left-aligned label
    function lbl(str, y)
        uicontrol(fig,'Style','text','Units','normalized', ...
            'Position',[LX y LW RH],'String',str,'FontSize',12, ...
            'FontWeight','bold','HorizontalAlignment','left');
    end

% ── DataFolder ──────────────────────────────────────────────────────────────
lbl('Working folder:', Y1);
edit_DataFolder = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y1 EWb RH],'String',result.DataFolder,'FontSize',12, ...
    'TooltipString','Root folder of the experiment; holds the Iq and Images subfolders (cfg.DataFolder)');
uicontrol(fig,'Style','pushbutton','String','Browse...','Units','normalized', ...
    'Position',[BX Y1 BW RH],'FontSize',12,'Callback',@browseDataFolder);

% ── Export folder ────────────────────────────────────────────────────────────
lbl('Export folder name:', Y2);
edit_exportFolder = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y2 EL RH],'String',result.exportFolder,'FontSize',12);

% ── Output q unit ────────────────────────────────────────────────────────────
lbl('Output q unit:', Y3);
qChoices = {'nm-1','A-1'};
qVal = find(strcmp(qChoices, result.outputQUnit), 1); if isempty(qVal), qVal=1; end
popup_outputQUnit = uicontrol(fig,'Style','popupmenu','Units','normalized', ...
    'Position',[EX Y3+0.006 ES+0.03 RH-0.008],'String',qChoices,'Value',qVal,'FontSize',12);

% ── Separator 1 ──────────────────────────────────────────────────────────────
uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[LX SP1 0.94 0.009],'BackgroundColor',[0.72 0.72 0.72]);

% ── nHeaderLines ─────────────────────────────────────────────────────────────
lbl('Header lines in .dat files:', Y4);
edit_nHdr = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y4 ES RH],'String',num2str(result.nHeaderLines),'FontSize',12);

% ── Default join SAXS ────────────────────────────────────────────────────────
lbl('Default join point SAXS [nm^-1]:', Y5);
edit_pjSAXS = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y5 ES RH],'String',num2str(result.pointOfJoining_SAXS),'FontSize',12);

% ── Default join Full ─────────────────────────────────────────────────────────
lbl('Default join point Full [nm^-1]:', Y6);
edit_pjFull = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y6 ES RH],'String',num2str(result.pointOfJoining_Full),'FontSize',12);

% ── Separator 2 ──────────────────────────────────────────────────────────────
uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[LX SP2 0.94 0.009],'BackgroundColor',[0.72 0.72 0.72]);

% ── Image subfolder ────────────────────────────────────────────────────────────
lbl('Images subfolder:', Y8);
if ~isfield(result,'imgSubfolder'), result.imgSubfolder = 'Images'; end
if ~isfield(result,'iqSubfolder'),  result.iqSubfolder  = 'Iq';     end
edit_imgSubfolder = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y8 EWb RH],'String',result.imgSubfolder,'FontSize',12, ...
    'TooltipString','Subfolder inside Working folder that holds raw detector images');
uicontrol(fig,'Style','pushbutton','String','Browse...','Units','normalized', ...
    'Position',[BX Y8 BW RH],'FontSize',12,'Callback',@browseImgFolder);

% ── Iq subfolder ──────────────────────────────────────────────────────────────
lbl('Iq subfolder:', Y9);
edit_iqSubfolder = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y9 EWb RH],'String',result.iqSubfolder,'FontSize',12, ...
    'TooltipString','Subfolder inside Working folder that holds integrated .dat files');
uicontrol(fig,'Style','pushbutton','String','Browse...','Units','normalized', ...
    'Position',[BX Y9 BW RH],'FontSize',12,'Callback',@browseIqFolder);

% ── Auto-detect button ────────────────────────────────────────────────────────
uicontrol(fig,'Style','pushbutton','String','Auto-detect both subfolders','Units','normalized', ...
    'Position',[EX Yauto BX+BW-EX RH],'FontSize',12,'Callback',@onAutoDetect, ...
    'TooltipString','Scan the Working folder for recognised subfolder names');

% ── Image extension + halfbox (shared row) ────────────────────────────────────
lbl('Halfbox [px]:', Y10);
edit_halfbox = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX Y10 ES RH],'String',num2str(result.halfbox),'FontSize',12);
uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[EX+ES+0.02 Y10 0.10 RH],'String','Img ext:', ...
    'FontSize',12,'HorizontalAlignment','right','FontWeight','bold');
edit_imgExt = uicontrol(fig,'Style','edit','Units','normalized', ...
    'Position',[EX+ES+0.13 Y10 0.14 RH],'String',result.imgExt,'FontSize',12);

% ── Validation message ────────────────────────────────────────────────────────
msgLabel = uicontrol(fig,'Style','text','Units','normalized', ...
    'Position',[LX VM 0.94 0.035],'String','','FontSize',12, ...
    'ForegroundColor',[0.7 0 0],'HorizontalAlignment','left');

% ── OK / Cancel ───────────────────────────────────────────────────────────────
uicontrol(fig,'Style','pushbutton','String','OK','Units','normalized', ...
    'Position',[0.06 YB 0.38 0.065],'FontSize',12,'FontWeight','bold', ...
    'BackgroundColor',[0.82 0.94 0.82],'Callback',@onOK);
uicontrol(fig,'Style','pushbutton','String','Cancel','Units','normalized', ...
    'Position',[0.56 YB 0.38 0.065],'FontSize',12,'Callback',@onCancel);

uiwait(fig);

% ── Callbacks ─────────────────────────────────────────────────────────────────
    function browseDataFolder(~, ~)
        d = uigetdir(edit_DataFolder.String, 'Select working folder');
        if ~isequal(d, 0), edit_DataFolder.String = d; end
    end

    function onOK(~, ~)
        pjSAXS   = str2double(edit_pjSAXS.String);
        pjFull   = str2double(edit_pjFull.String);
        nHdr     = str2double(edit_nHdr.String);
        halfboxV = str2double(edit_halfbox.String);
        problems = {};
        if isnan(pjSAXS) || pjSAXS <= 0
            problems{end+1} = 'Join SAXS must be a positive number.'; end
        if isnan(pjFull) || pjFull <= 0
            problems{end+1} = 'Join Full must be a positive number.'; end
        if isnan(nHdr) || nHdr < 0 || nHdr ~= round(nHdr)
            problems{end+1} = 'Header lines must be a non-negative integer.'; end
        if isnan(halfboxV) || halfboxV < 0 || halfboxV ~= round(halfboxV)
            problems{end+1} = 'Halfbox must be a non-negative integer.'; end
        if isempty(strtrim(edit_DataFolder.String))
            problems{end+1} = 'Working folder cannot be empty.'; end
        if ~isempty(problems)
            msgLabel.String = strjoin(problems, '   '); return
        end
        result.DataFolder          = edit_DataFolder.String;
        result.exportFolder        = edit_exportFolder.String;
        result.outputQUnit         = qChoices{popup_outputQUnit.Value};
        result.pointOfJoining_SAXS = pjSAXS;
        result.pointOfJoining_Full = pjFull;
        result.nHeaderLines        = nHdr;
        result.halfbox             = halfboxV;
        result.imgSubfolder        = strtrim(edit_imgSubfolder.String);
        result.iqSubfolder         = strtrim(edit_iqSubfolder.String);
        ext = strtrim(edit_imgExt.String);
        if ~isempty(ext) && ext(1) ~= '.', ext = ['.', ext]; end   % "tiff" -> ".tiff"
        result.imgExt              = ext;
        settings = result;
        uiresume(fig); delete(fig);
    end

    function onCancel(~, ~)
        uiresume(fig); delete(fig);
    end

    function browseImgFolder(~,~)
        base = strtrim(edit_DataFolder.String);
        if isempty(base) || ~exist(base,'dir')
            msgbox('Set a valid Working folder first.','Browse','warn'); return;
        end
        chosen = uigetdir(base, 'Select Images subfolder');
        if ischar(chosen) && ~isequal(chosen,0)
            % Store only the subfolder name relative to the working folder
            if strncmp(chosen, base, length(base))
                rel = chosen(length(base)+2:end);   % strip leading separator
            else
                rel = chosen;   % user picked outside working folder -- store full path
            end
            edit_imgSubfolder.String = rel;
        end
    end

    function browseIqFolder(~,~)
        base = strtrim(edit_DataFolder.String);
        if isempty(base) || ~exist(base,'dir')
            msgbox('Set a valid Working folder first.','Browse','warn'); return;
        end
        chosen = uigetdir(base, 'Select Iq subfolder');
        if ischar(chosen) && ~isequal(chosen,0)
            if strncmp(chosen, base, length(base))
                rel = chosen(length(base)+2:end);
            else
                rel = chosen;
            end
            edit_iqSubfolder.String = rel;
        end
    end

    function onAutoDetect(~,~)
        % Scan the Working folder and fill subfolder names automatically.
        base = strtrim(edit_DataFolder.String);
        if isempty(base) || ~exist(base,'dir')
            msgbox('Please set a valid Working folder first.','Auto-detect','warn');
            return;
        end
        candidates_img = {'Images','images','Data','data','RawData','raw'};
        candidates_iq  = {'Iq','IQ','iq','integrated','Integrated','azimuthal'};
        found_img = '';
        for ci = 1:numel(candidates_img)
            if exist(fullfile(base,candidates_img{ci}),'dir')
                found_img = candidates_img{ci}; break;
            end
        end
        found_iq = '';
        for ci = 1:numel(candidates_iq)
            if exist(fullfile(base,candidates_iq{ci}),'dir')
                found_iq = candidates_iq{ci}; break;
            end
        end
        if ~isempty(found_img), edit_imgSubfolder.String = found_img; end
        if ~isempty(found_iq),  edit_iqSubfolder.String  = found_iq;  end
        if isempty(found_img) && isempty(found_iq)
            msgbox('No recognised subfolders found. Enter names manually.','Auto-detect');
        else
            msgbox(sprintf('Found: Images=''%s''  Iq=''%s''',found_img,found_iq),'Auto-detect');
        end
    end

end

function s = defaultSettings()
    s.DataFolder          = '';
    s.exportFolder        = 'exported';
    s.masterTableFile     = '';
    s.outputQUnit         = 'nm-1';
    s.pointOfJoining_SAXS = 0.6;
    s.pointOfJoining_Full = 6.5;
    s.nHeaderLines        = 23;
    s.halfbox             = 5;
    s.imgExt              = '.tiff';
    s.imgSubfolder        = 'Images';   % subfolder inside DataFolder for raw images
    s.iqSubfolder         = 'Iq';       % subfolder inside DataFolder for integrated .dat files
end
