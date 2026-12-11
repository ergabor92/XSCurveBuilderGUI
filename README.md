# XSCurveBuilderGUI

**Processing of 1D integrated X-ray scattering curves (SAXS/WAXS) in MATLAB**

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

CurveBuilderGUI takes the 1D curves integrated with [pyFAI](https://github.com/silx-kit/pyFAI) from up to three
sample-to-detector distances (lowQ, midQ, highQ), subtracts the background, optionally rebins and smooths them,
merges them into one continuous curve and exports the result. Every step can be inspected and fine-tuned in
interactive curve browsers.

Version 1.6 · Created by Dr. Gabor Ersek · Free software under the GNU General Public License v3 (see [LICENSE](LICENSE)).

**Quick start:** put `CurveBuilderGUI.m`, `ProcessingSettingsDialog.m` and `launch_pipeline_curve_browser.m` in one
folder, add it to the MATLAB path and run `CurveBuilderGUI` (see [3 Getting Started](#3-getting-started)).

| Part | Contents | Audience |
|---|---|---|
| Part 1 | User Guide — plain language walkthrough | All users, including first-time users |
| Part 2 | Technical Reference — code-level detail | Developers and advanced users |

## Contents

- [Part 1 — User Guide](#part-1--user-guide)
  - [1 What Does CurveBuilderGUI Do?](#1-what-does-curvebuildergui-do)
    - [1.1 Key ideas](#11-key-ideas)
  - [2 Organising Your Data](#2-organising-your-data)
    - [2.1 Example layout](#21-example-layout)
    - [2.2 What the software reads from the .dat header](#22-what-the-software-reads-from-the-dat-header)
  - [3 Getting Started](#3-getting-started)
    - [3.1 Required files](#31-required-files)
    - [3.2 Add the folder to the MATLAB path](#32-add-the-folder-to-the-matlab-path)
    - [3.3 Launching](#33-launching)
    - [3.4 Settings](#34-settings)
  - [4 Building the Master Table](#4-building-the-master-table)
    - [4.1 Creating the table](#41-creating-the-table)
    - [4.2 What to fill in](#42-what-to-fill-in)
    - [4.3 Managing rows](#43-managing-rows)
    - [4.4 Loading master tables from earlier versions](#44-loading-master-tables-from-earlier-versions)
  - [5 Running the Processing Pipeline](#5-running-the-processing-pipeline)
    - [5.1 Supported detector combinations](#51-supported-detector-combinations)
  - [6 Inspecting and Refining the Results](#6-inspecting-and-refining-the-results)
    - [6.1 Plot Single — background subtraction, rebinning, and smoothing](#61-plot-single--background-subtraction-rebinning-and-smoothing)
    - [6.2 Plot Merged — stitching](#62-plot-merged--stitching)
    - [6.3 Choosing the x-axis unit: nm⁻¹, Å⁻¹ or 2θ](#63-choosing-the-x-axis-unit-nm¹-å¹-or-2θ)
  - [7 Exporting the Results](#7-exporting-the-results)
    - [7.1 Project name and q unit](#71-project-name-and-q-unit)
    - [7.2 What gets saved](#72-what-gets-saved)
    - [7.3 Export to MATLAB workspace](#73-export-to-matlab-workspace)
    - [7.4 Saving and closing](#74-saving-and-closing)
  - [8 Step-by-Step Workflow](#8-step-by-step-workflow)
  - [9 Troubleshooting](#9-troubleshooting)
- [Part 2 — Technical Reference](#part-2--technical-reference)
  - [10 Code Architecture](#10-code-architecture)
    - [10.1 State struct S — key fields](#101-state-struct-s--key-fields)
    - [10.2 Master table — column reference (32 columns)](#102-master-table--column-reference-32-columns)
    - [10.3 cfg struct fields](#103-cfg-struct-fields)
  - [11 Pipeline Functions](#11-pipeline-functions)
    - [11.1 step1_detectActivity()](#111-step1_detectactivity)
    - [11.2 step2_readData()](#112-step2_readdata)
    - [11.3 step3_computeI0()](#113-step3_computei0)
    - [11.4 normFactor(t, th)](#114-normfactort-th)
    - [11.5 step4_subtractBackground()](#115-step4_subtractbackground)
    - [11.6 rebin_smooth_Iq_func(q, I, dI, Nbins, SmoothWindow, LogBins)](#116-rebin_smooth_iq_funcq-i-di-nbins-smoothwindow-logbins)
    - [11.7 step4b_rebinSmooth() and rebinSmoothSample(k, det)](#117-step4b_rebinsmooth-and-rebinsmoothsamplek-det)
    - [11.8 getRebinnedOrSub(k, det)](#118-getrebinnedorsubk-det)
    - [11.9 buildSAXSForSample(k)](#119-buildsaxsforsamplek)
    - [11.10 buildFullForSample(k)](#1110-buildfullforsamplek)
    - [11.11 step5_buildMerged()](#1111-step5_buildmerged)
    - [11.12 sampleType assignment](#1112-sampletype-assignment)
    - [11.13 State helpers](#1113-state-helpers)
    - [11.14 getScaledComponents(masterRow)](#1114-getscaledcomponentsmasterrow)
  - [12 Callback Architecture](#12-callback-architecture)
    - [12.1 getLiveMasterTable()](#121-getlivemastertable)
    - [12.2 bgSubInfo — Plot Single browser](#122-bgsubinfo--plot-single-browser)
    - [12.3 mergeSubInfo — Plot Merged browser](#123-mergesubinfo--plot-merged-browser)
    - [12.4 Master-table edits (onTableCellEdit)](#124-master-table-edits-ontablecelledit)
  - [13 Browser, Units, Offsets, and Component View](#13-browser-units-offsets-and-component-view)
    - [13.1 x-axis units](#131-x-axis-units)
    - [13.2 Y-axis label](#132-y-axis-label)
    - [13.3 refresh_overlays()](#133-refresh_overlays)
    - [13.4 Vertical offset system](#134-vertical-offset-system)
    - [13.5 Component view](#135-component-view)
    - [13.6 Show All Raw / Subtract All](#136-show-all-raw--subtract-all)
    - [13.7 View state and refresh](#137-view-state-and-refresh)
  - [14 Export — Technical Detail](#14-export--technical-detail)
    - [14.1 Project name prefix](#141-project-name-prefix)
    - [14.2 Detector guards and masks](#142-detector-guards-and-masks)
    - [14.3 writeDat(fname, q, I, dI, names, qLabel, forcePerSample)](#143-writedatfname-q-i-di-names-qlabel-forcepersample)
    - [14.4 Loading old master tables](#144-loading-old-master-tables)
  - [15 File I/O](#15-file-io)
    - [15.1 readDat(filepath, nHdr)](#151-readdatfilepath-nhdr)
    - [15.2 detectQUnit(filepath, nHdr)](#152-detectqunitfilepath-nhdr)
    - [15.3 readPONI(filepath, nHdr)](#153-readponifilepath-nhdr)
    - [15.4 readWavelength(filepath, nHdr)](#154-readwavelengthfilepath-nhdr)
    - [15.5 Input .dat format (pyFAI)](#155-input-dat-format-pyfai)
    - [15.6 onRefreshFiles()](#156-onrefreshfiles)
    - [15.7 safeCol(T, col, row, default)](#157-safecolt-col-row-default)
  - [16 Glossary](#16-glossary)
  - [Impressum](#impressum)

# Part 1 — User Guide

*Audience: All users including first-time users.* Plain-language explanations of what the software does and how to use it. No programming knowledge required.

## 1 What Does CurveBuilderGUI Do?

CurveBuilderGUI processes 1D integrated X-ray scattering curves. After azimuthal integration (for example with pyFAI), each detector produces a text file containing scattering intensity as a function of the scattering vector q. This software takes those files and:

- Subtracts the background (solvent, capillary, or buffer) from each sample measurement.
- Optionally rebins (to fewer points) and smooths the subtracted curves before merging.
- Stitches together curves from up to three detectors — lowQ (3 m), midQ (24 cm) and highQ (8 cm) sample-to-detector distance — into a single continuous profile. Any combination of these distances can be used, including a single one.
- Lets you inspect and fine-tune every step interactively, with q in nm⁻¹ or Å⁻¹, or the scattering angle 2θ, on the x-axis.
- Exports the final curves as text files.

The software works with data collected in transmission geometry. It does *not* do azimuthal integration, masking, or any 2D processing — it starts from already-integrated 1D curves in .dat files.

### 1.1 Key ideas

| Concept | What it means in plain language |
|---|---|
| lowQ / midQ / highQ | Names of the three detector positions by the q range they cover: **lowQ** = 3 m, **midQ** = 24 cm and **highQ** = 8 cm sample-to-detector distance. Table columns, plot labels and exported file names all use these names. |
| Background subtraction | Your sample measurement always contains scattering from the container, solvent, and air. Subtracting a measurement taken with buffer (but no sample) removes this unwanted signal. |
| Scaling factor (SF) | Before subtracting, the background curve is multiplied by a number (the SF). Normally SF = 1, but you can adjust it if the background needs to be weighted differently. |
| Normalisation (time × thickness) | Each curve is divided by its measurement time (seconds) and sample thickness (mm) before subtraction. This puts all curves on a common per-second, per-mm scale. Defaults (time = 1 s, thickness = 1 mm) leave the data unchanged if you do not fill these columns; a value of 0 is also treated as 1. Result units: counts s⁻¹ mm⁻¹. |
| Rebinning | Groups nearby q points into fewer bins, with linear or logarithmic spacing (Binning). Reduces noise and file size. BinNumber sets the number of points; by default it equals the number of points in the .dat file, which means no rebinning. |
| Smoothing | Applies a moving average over the rebinned (or subtracted) curve. The window size controls how many adjacent points are averaged. 0 or 1 = no smoothing. |
| Merging / stitching | Different detectors cover different q ranges. The lowQ detector covers small q; the midQ detector covers mid-q; the highQ detector covers large q. Merging combines them into one continuous curve. Any subset of detectors can be present ([Section 5.1](#51-supported-detector-combinations)). |
| Join point | The q value where two detector curves are stitched together. Choose a region where both detectors have good overlap and agree on the intensity. |
| Merging scaling factor (MF) | The midQ detector is the intensity reference. The lowQ curve is multiplied by MFlowQ to match the midQ level; the highQ curve is multiplied by MFhighQ to match the merged small-angle curve. MF is calculated automatically by comparing the two curves at every q point in the overlap region near the join and averaging. A factor is only used when that join actually happens. |
| 2θ (two-theta) | The scattering angle, an alternative x-axis to q: 2θ = 2·arcsin(qλ / 4π). It needs the X-ray wavelength λ, which the software reads from the .dat file header. |
| Master table | A spreadsheet inside the software holding all file names and parameters for every sample. Editing a value immediately updates the affected curves. |

## 2 Organising Your Data

The working folder is the single root directory where all your measurement data lives — the raw detector images, the integrated 1D curves, and everything the software produces. You set it once in Settings and everything else is found automatically.

The working folder must contain two subfolders: one for the integrated .dat files and one for the raw detector images. The subfolder names are configurable in Settings. If you name them **Iq/** and **Images/** the software detects them automatically when you click **Auto-detect both subfolders** in Settings.

```text
WorkingFolder/
   Iq/       <-- integrated 1D .dat files
   Images/   <-- raw detector images (optional, only for automatic I0)
```

The image file and the corresponding integrated .dat file must have exactly the same base name. For example:

```text
Iq/      0017375_buffer_3m.dat
Images/  0017375_buffer_3m.tiff
```

In the master table you enter only the base name — no path, no .dat extension. The software constructs the full path from the working folder and subfolder names.

> **Note:** The Images/ subfolder is only needed for automatic I0 extraction. If you supply I0 values manually or leave them at 0 without images, Images/ does not need to exist.

### 2.1 Example layout

```text
run042/          <-- working folder: all data for this experiment
   Iq/
      buffer_3m.dat
      sample1_3m.dat
      buffer_24cm.dat
      sample1_24cm.dat
   Images/
      buffer_3m.tiff
      sample1_3m.tiff
      ...
```

Here the working folder is run042. Because the subfolders are named Iq and Images, clicking **Auto-detect both subfolders** in Settings fills in both names automatically.

### 2.2 What the software reads from the .dat header

The integrated files written by pyFAI start with a block of comment lines. CurveBuilderGUI uses three of them: the beam centre (PONI) and pixel size for automatic I0, and the wavelength for the 2θ axis. The q unit is taken from the column-header line.

```text
# PONI: 6.862e-02, 6.947e-02 m                      <- beam centre (I0)
# Detector ...  PixelSize= 6.800e-05, 6.800e-05 m  <- or "PixelSize= 172µm"
# Wavelength: 1.5413e-10 m                          <- used for 2θ
#       q_nm^-1             I           sigma      <- q unit (nm^-1 or A^-1)
```

## 3 Getting Started

### 3.1 Required files

| File | Purpose |
|---|---|
| CurveBuilderGUI.m | Main program. Run this to open the software. |
| ProcessingSettingsDialog.m | Settings window. Opened automatically on startup. |
| launch_pipeline_curve_browser.m | Curve browser used for all plots. |

### 3.2 Add the folder to the MATLAB path

Before using CurveBuilderGUI, the folder containing all three .m files must be added to the MATLAB path. If it is not, MATLAB cannot find the function and running it fails with an error such as *Undefined function or variable CurveBuilderGUI*.

Use any one of the following methods. This only needs to be done once per MATLAB installation, or every session if you choose not to save the path:

- **Home** tab → **Set Path** → **Add Folder...** → select the folder → **Save** → **Close**.
- Right-click the folder in the Current Folder browser → **Add to Path** → **Selected Folder**.
- From the Command Window:

```text
addpath('C:\path\to\CurveBuilderGUI_folder')   % adjust to your actual folder
```

To make the path permanent across MATLAB restarts, follow addpath with savepath, or use **Set Path** → **Save**:

```text
addpath('C:\path\to\CurveBuilderGUI_folder')
savepath
```

#### Checking if the folder is already on the path

```text
which CurveBuilderGUI
```

If the folder is on the path, MATLAB prints the full path to the file. If it prints *CurveBuilderGUI not found*, the folder must be added using one of the methods above.

### 3.3 Launching

```text
CurveBuilderGUI
```

The main window opens with three areas: the master table at the top, a row of action buttons in the middle, and a log panel at the bottom. Every action is recorded in the log with a time stamp.

The master-table panel also contains a **Refresh image list** button. Clicking it scans the configured Images subfolder and cross-checks file names against the Iq subfolder, reporting any mismatches in both directions. It also fills the file-name drop-down lists of the table.

### 3.4 Settings

The Settings window opens automatically at startup and from the **Settings...** button. The most important field is the **Working folder**. Fill in:

| Setting | Default | What to enter |
|---|---|---|
| Working folder | (empty) | Click Browse and select the working folder containing all your data. The Iq and Images subfolders must be inside it. |
| Export folder name | exported | Subfolder (relative to the working folder) where exported files are written. |
| Output q unit | nm⁻¹ | Default q unit of *exported* files (nm⁻¹ or Å⁻¹; can be changed per export). The unit of the input files is detected automatically from their header. |
| Header lines in .dat files | 23 | Number of comment lines at the top of each .dat file before the data starts. |
| Default join point SAXS | 0.6 nm⁻¹ | q value where lowQ and midQ curves are joined, unless a per-sample value is set. |
| Default join point Full | 6.5 nm⁻¹ | q value where the small-angle curve (lowQ and/or midQ) and highQ are joined. |
| Images subfolder | Images | Subfolder holding raw detector images. Click Browse or use Auto-detect both subfolders. |
| Iq subfolder | Iq | Subfolder holding the integrated .dat files. Click Browse or use Auto-detect both subfolders. |
| Halfbox [px] | 5 | Half-size of the pixel box around the beam centre used for automatic I0 extraction. |
| Img ext | .tiff | File extension of raw detector images (the leading dot is added if you leave it out). |

> **Note:** Auto-detect both subfolders scans the working folder for subfolders with recognised names (Images, images, Data, Iq, iq, integrated, ...) and fills both fields automatically. Changing a join-point default also updates every table row that still holds the previous default; the merge factors of those rows are reset to 0 and recomputed. Changing the working folder, a subfolder, the header lines, the image extension or the halfbox after Process Data requires Process Data again.

## 4 Building the Master Table

The master table is the heart of the software. Every row is one measurement, and every parameter that controls the processing is stored here. After processing, editing a value immediately updates the affected curves and any open browser.

### 4.1 Creating the table

Click **New table**. A table with one row named "Background" and all required columns appears. Click **Add row** for each sample.

**Row 1 is always the background** (buffer, solvent, empty capillary). Every other row is a sample. To make another row the background, select it and click **Set as background**.

### 4.2 What to fill in

The column names below are those of the .xlsx file. The table in the window shows them in a readable form, with a space before the detector and the unit added, e.g. SampleThickness_lowQ is shown as "SampleThickness lowQ [mm]" and JoinPoint_SAXS as "JoinPoint SAXS [nm^-1]".

| Column | Default | What to enter |
|---|---|---|
| Sample_name | — | A short label, e.g. "buffer" or "BSA_2mgml". Used in plots and exported column names. |
| filename_lowQ / midQ / highQ | — | Base name of the detector file — no path, no .dat. Leave empty or "-" if there is no data for that distance. Fill only the distances you measured: any combination works. |
| I0_lowQ / I0_midQ / I0_highQ | 0 | Transmitted beam intensity. Leave at 0 to extract it from the images automatically. If it stays 0 (no image), SF is used directly without I0 correction. |
| SubtractionScalingFactor\* | 1 | How much background to subtract. Start with 1. Refine interactively using the Edit button in Plot Single. |
| BinninglowQ/midQ/highQ | linear | Bin spacing, chosen from a drop-down: **linear** or **log**. Linear matches the q grid pyFAI writes; log gives equal point density per decade, often preferred for SAXS. Only used when BinNumber is smaller than the file's point count. |
| BinNumberlowQ/midQ/highQ | 0 → file | Number of points after rebinning. 0 = not set: on Process Data it is replaced by the number of points in that row's .dat file (no rebinning). Enter a smaller number (e.g. 150) to rebin. Typing 0 later resets it to the file's point count. |
| SmoothWindow_lowQ/midQ/highQ | 0 | Moving-average window size applied after rebinning. 0 or 1 = no smoothing. Smoothing is applied whether or not the curve is rebinned. |
| MergingScalingFactorlowQ / highQ | 0 | Scale factors for merging. Leave at 0 — auto-computed. MFlowQ is only used when lowQ and midQ are both present; MFhighQ only when highQ and at least one of lowQ / midQ are present. |
| JoinPoint_SAXS / Full | from Settings | Per-sample join q. Filled with the Settings default; entering 0 sets the default again. Changing it resets the matching MF to 0 so it is recomputed at the new q. |
| MeasurementTime_lowQ/midQ/highQ | 1 s | Exposure time in seconds. Used to normalise intensity before subtraction. 0 is treated as 1. |
| SampleThickness_lowQ/midQ/highQ | 1 mm | Sample thickness in mm. Used to normalise intensity before subtraction. 0 is treated as 1. |
| AppliedCurrent_lowQ/midQ/highQ | 20 mA | Stored for reference; not used in any calculation. |

> **Note:** A blank filename or a hyphen "-" marks that detector as inactive for that row. The table is saved to its .xlsx file automatically after every edit. Merge-factor and join-point cells are locked for rows whose detector combination does not use them.

### 4.3 Managing rows

| Button | Effect |
|---|---|
| Add row | Appends a new sample row with default values. |
| Delete | Removes the selected row. |
| Move up / Move down | Moves the selected row. |
| Duplicate | Inserts a copy of the selected row below it (name + "_copy"). |
| Set as background | Moves the selected row to row 1. |
| Load .xlsx... / Save .xlsx... | Opens or saves a table. Old files missing newer columns are completed with defaults on load. |
| New table | Starts an empty, unsaved table. |

> **Note:** After Process Data, adding, deleting, moving or duplicating rows and Set as background keep the processed data: it is re-ordered with the rows, subtraction and merging are recomputed (a new background is used at once) and open browsers are refreshed. A row you add is empty; fill in its file names and click Process Data to include it. Loading or creating a table discards the processed data; so does a row change after a file name or a data setting was changed (click Process Data first to keep them).

### 4.4 Loading master tables from earlier versions

Tables saved by earlier versions are converted when you load them; the log reports the conversion. The converted table is written back in the current layout on the next automatic save.

| Table from | What happens on loading |
|---|---|
| Any table with 3m / 24cm / 8cm column names | Columns are renamed to lowQ / midQ / highQ (filename_3m → filename_lowQ, I0_24cm → I0_midQ, MergingScalingFactor8cm → MergingScalingFactorhighQ, Binning3m → BinninglowQ, ...). Values are unchanged. |
| MasterTableBuilder / original 12-column tables | All missing columns are added with their defaults (Binning = linear, BinNumber = 0, SF = 1, time = 1 s, thickness = 1 mm, ...). |
| Earlier CurveBuilderGUI versions (NbinsRebin_\*, LogBins_\*) | **NbinsRebin** becomes **BinNumber** (rounded; blank, negative or text entries become 0). **LogBins** becomes **Binning**: log only where the row was rebinned with log bins before (NbinsRebin &gt; 0 and LogBins = 1), so earlier results are reproduced; linear everywhere else. The old columns are removed. |
| Tables with columns you added yourself | Extra columns (e.g. "Notes") are kept after the standard columns; new rows get an empty value in them. |

> **Note:** A Binning cell is read as log when it starts with "log" or holds a non-zero number (e.g. 1 typed in Excel); anything else, including an empty cell, is read as linear. BinNumber is rounded to a whole number and negative values become 0.

## 5 Running the Processing Pipeline

Click **Process Data**. The steps below run in sequence, each time starting from a clean state. Watch the log panel for progress, warnings and error messages.

| Step | What it does |
|---|---|
| 1 — Detect activity | Checks which detector file names are filled in for each row. Warns if a sample has an active detector but the background does not. |
| 2 — Read data | Loads all .dat files from DataFolder/iqSubfolder/. Detects the q unit (nm⁻¹ or Å⁻¹) from the file header and converts to nm⁻¹ internally. Reads the X-ray wavelength from the header (for 2θ). Sets every BinNumber that is 0 to the file's number of points. |
| 3 — Compute I0 | Extracts transmitted beam intensity from raw images in DataFolder/imgSubfolder/ (only when I0 = 0). Reads the beam centre and pixel size from the .dat header. |
| 4 — Background subtraction | Normalises each curve by its measurement time (s) and sample thickness (mm), then subtracts the normalised background: I_sub = I_sample/(t_s·th_s) − f · I_bg/(t_b·th_b), with f = (I0_s/I0_b)·SF when both I0 values are known, else f = SF. Result units: counts s⁻¹ mm⁻¹. |
| 4b — Rebin / smooth | For each active sample and detector: (a) rebin the subtracted curve into BinNumber linear- or log-spaced bins (Binning), skipped when BinNumber equals the file's point count; (b) apply a moving average of window SmoothWindow (skipped when SmoothWindow ≤ 1). The rebinned/smoothed data is used for all subsequent merging and plotting. |
| 5 — Build merged curves | Stitches the available detector curves of each sample, using midQ as the intensity reference when it is present. Every detector combination is supported — see 5.1. Auto-computed merge factors are written to the table. |

After a successful run the status bar turns green and the Plot and Save buttons become active. If a run fails, the error is shown in the status bar and the Plot and Save buttons are disabled.

> **Note:** The most common error is a filename mismatch. Check that the base name in the table matches the file in the Iq subfolder exactly, including capitalisation.

### 5.1 Supported detector combinations

Each sample is classified by the distances active for *both* sample and background. The type decides the joins, the editable M-popup fields and the export file.

> **Note:** lowQ and highQ usually leave a q gap: for lowQ_highQ the merge factor is extrapolated (log warning). Check it in Plot Merged and set MFhighQ by hand if needed.

| Active distances | Type | How the curve is built | Export file |
|---|---|---|---|
| lowQ + midQ + highQ | full | lowQ ×MFlowQ joined to midQ at Join SAXS; highQ ×MFhighQ joined at Join Full. | full_merged.dat |
| lowQ + midQ | SAXS | lowQ ×MFlowQ joined to midQ at Join SAXS. | SAXS_merged.dat |
| midQ + highQ | large_angle | highQ ×MFhighQ joined to midQ at Join Full. | large_angle.dat |
| lowQ + highQ | lowQ_highQ | highQ ×MFhighQ joined to lowQ at Join Full. | full_merged.dat |
| lowQ only | lowQ | Subtracted lowQ curve, no join. | SAXS_merged.dat |
| midQ only | midQ | Subtracted midQ curve, no join. | SAXS_merged.dat |
| highQ only | highQ | Subtracted highQ curve, no join. | large_angle.dat |

## 6 Inspecting and Refining the Results

Browsers stay up to date: every change made in a browser or in the table is shown at once, and Process Data or a row change refreshes all open browsers in place — window position, units, qⁿ, axis settings, offsets and hidden curves are kept (matched by sample name). Open Edit, M, offset and power-law windows close at a refresh, and power-law overlays are not carried over. After loading or creating a table, or changing a file name or a data setting in Settings, open browsers are marked "[outdated - click Process Data]" and do not accept edits until the next Process Data. In the Show All Raw view a browser keeps showing the raw counts; Subtract All brings back the latest processed curves.

### 6.1 Plot Single — background subtraction, rebinning, and smoothing

Click **Plot Single** and choose a detector. A browser shows all processed sample curves (subtracted → rebinned → smoothed) plus the raw background for reference. The plot always reflects the latest processing parameters.

Y-axis units adapt automatically: the processed view is labelled I (counts s⁻¹ mm⁻¹); raw data (after Show All Raw) is labelled I (counts); with scaling exponent n the label gains a qⁿ (or 2θⁿ) factor. The background curve is always shown as raw counts.

| Control | Effect |
|---|---|
| Edit button | Opens the three-section editor (see below). Label turns green (Edit\*) when subtraction is active (SF &gt; 0). Disabled for the background row. |
| All on / All off, checkboxes | Show or hide all / individual curves. |
| q units | x-axis unit: nm⁻¹, Å⁻¹ or 2θ (deg). See [Section 6.3](#63-choosing-the-x-axis-unit-nm¹-å¹-or-2θ). |
| Plot I\*q^n | Multiplies the intensity by xⁿ. Enter 2 for a Kratky plot; 0 to return to I vs q. |
| q range / I range, Reset X / Y | Set the axis limits or reset them to the visible data. |
| X / Y scale | Logarithmic or linear axes. |
| Zoom, Crosshair | Zoom with the mouse, or read the x and I values of the nearest curve. |
| Subtract All / Show All Raw | Subtract All shows the latest processed curve for every sample. Show All Raw switches to un-normalised, un-subtracted detector counts on the original q grid. |
| Add Power Law A/q^n | Overlays a power law; A and n are pre-fitted to the first visible curve. |
| Adjust Offsets... | Shifts curves up or down for easier comparison (display only, no data change). |

#### The Edit popup

Click **Edit** next to any sample curve to open an editor with three sections:

| Section | Fields | Effect |
|---|---|---|
| Background Subtraction | SubtractionScalingFactor (effective factor shown in blue) | Changes how much background is removed. **Remove BG (SF = 0)** shows the normalised sample only. |
| Binning | Number of points (0 = as in file); Binning: linear / log | Rebins the subtracted curve when the number is smaller than the file's point count. After Apply the field shows the stored value (0 is replaced by the point count). |
| Smoothing | Window size (0 or 1 = off) | Moving average over the rebinned curve. Larger windows give smoother curves at the cost of resolution. |

- **Apply All** — applies all three sections; the curve, the table and the merged curves update immediately.
- **Apply &amp; Close** — applies and closes the popup.
- Each field also applies immediately when you press Enter.

> **Note:** If the subtracted curve dips below zero, the background is over-subtracted — reduce SF (try 0.95, 0.9, ...). If background features remain, increase SF slightly above 1.

### 6.2 Plot Merged — stitching

Click **Plot Merged**. Every sample with at least one active distance is listed, with its type ([Section 5.1](#51-supported-detector-combinations)) in brackets. Click **Show Components** to overlay the detector contributions as filled circles (lowQ lighter, midQ in the curve colour, highQ darker) with dashed tick marks at the join points. Circles show the rebinned and smoothed data with the merge factors applied — exactly what gets stitched. Tick marks are drawn only for joins that the sample actually has.

Good merging: circles from adjacent detectors overlap smoothly at the tick mark. A visible step means the MF or join point needs adjustment. Click **M** next to the sample:

| M popup field | What it controls | Editable for types |
|---|---|---|
| Join SAXS [nm⁻¹] | q value where lowQ and midQ are joined. | full, SAXS |
| Scale lowQ→midQ (MF) | Multiplier applied to the lowQ curve to match the midQ level. | full, SAXS |
| Join Full [nm⁻¹] | q value where the small-angle curve and highQ are joined. | full, large_angle, lowQ_highQ |
| Scale highQ→SAXS (MF) | Multiplier applied to the highQ curve to match the small-angle level. | full, large_angle, lowQ_highQ |

- Each field applies when you press Enter. **Apply** applies every field you changed. Negative values are ignored; a join point of 0 sets the Settings default.
- Changing a join point resets the matching MF to 0, so it is recomputed at the new position.
- **Default (midQ)** resets both MFs to 0 and recomputes them at the current join points.
- Fields that do not apply to the sample show NaN and are greyed out. Single-distance samples (lowQ, midQ, highQ) have nothing to merge, so all four fields are greyed out.

> **Note:** A join point outside the q-range of one of the two curves cannot be used: the log shows an error naming the sample and its merged curve is not updated. Enter a q inside the overlap region.

### 6.3 Choosing the x-axis unit: nm⁻¹, Å⁻¹ or 2θ

Both browsers have a **q units** drop-down with three choices. The data are always stored in nm⁻¹; the choice only changes the display.

| Choice | x-axis | Conversion from q in nm⁻¹ |
|---|---|---|
| nm^{-1} | q (nm⁻¹) | none |
| A^{-1} | q (Å⁻¹) | q[Å⁻¹] = 0.1 · q[nm⁻¹] |
| 2θ (deg) | 2θ (degrees) | 2θ = 2 · arcsin( q · λ / 4π ) · 180/π, with λ in nm |

λ is read from the `# Wavelength:` line of the .dat header during Process Data (for Cu Kα, 1.5413×10⁻¹⁰ m = 0.15413 nm). If no wavelength is found, choosing 2θ shows a warning and the axis stays in its previous unit.

Everything on the plot follows the unit: the curves, the axis limits, power-law overlays, component circles and join ticks, and the crosshair read-out. Vertical offsets are kept. With a scaling exponent n, the y-axis becomes I × (2θ)ⁿ in 2θ mode.

> **Note:** 2θ is a display unit only. Exported files are written in nm⁻¹ or Å⁻¹ ([Section 7](#7-exporting-the-results)).

## 7 Exporting the Results

Click **Save / Export** to open the export dialog. It is available after a successful Process Data run.

### 7.1 Project name and q unit

Type a project name (optional). It is prepended to every exported file name; for example, run042 produces run042_SAXS_merged.dat. Allowed characters: letters, digits and underscores; any other character is replaced with an underscore. Leave empty for no prefix.

**Output q unit** chooses nm⁻¹ or Å⁻¹ for the q columns of all exported .dat files (default from Settings).

### 7.2 What gets saved

Options for distances that were not used are greyed out. Under **Write curves as** you choose how the curves (raw, subtracted, rebinned/smoothed and merged) are written; you can tick both:

- **All curves in one file** (default) — one file per output type with all samples side by side, as listed in the table below.
- **One file per curve** — a separate file for every sample, named **TYPE_SAMPLENAME.dat** (with the project prefix in front), e.g. run042_subtracted_lowQ_BSA.dat, run042_SAXS_merged_BSA.dat or raw_highQ_buffer.dat. TYPE is the name of the combined file without .dat. Each file has three columns: q, I and I_error.

> **Note:** In the file name, characters other than letters, digits, "_", "-" and "." in the sample name become "_". If two samples have the same name, the second file gets _2, the third _3, and so on. The master table, the .mat file and the workspace export are not affected by this choice.

| Option / file | Contents | Column layout |
|---|---|---|
| SAXS merged → [pfx]SAXS_merged.dat | Types SAXS (lowQ + midQ), lowQ and midQ (single distance). | Per sample: q_Name, Name, Name_error side by side. |
| Full merged → [pfx]full_merged.dat | Types full (all three) and lowQ_highQ. | Per-sample layout. |
| Large angle → [pfx]large_angle.dat | Types large_angle (midQ + highQ) and highQ (single distance). | Per-sample layout. |
| Subtracted → [pfx]subtracted_lowQ/midQ/highQ.dat | Background-subtracted, normalised intensities. | Shared q, then I and I_error per sample. |
| Rebinned/Smoothed → [pfx]rebinnedsmoothed_lowQ/midQ/highQ.dat | Rebinned/smoothed curves (subtracted curve where rebinning is off). | Per-sample layout. |
| Raw → [pfx]raw_lowQ/midQ/highQ.dat | Raw (un-subtracted) data, background included. | Shared q layout. |
| Master table → [pfx][table]_updated.xlsx | The master table including auto-computed I0 and MF. | Excel. |
| All processed data → [pfx][table]_data.mat | All processed data arrays. | MATLAB .mat. |

### 7.3 Export to MATLAB workspace

Tick **Export to MATLAB workspace** to load the arrays into the MATLAB base workspace as individual variables (same layout as the .mat file):

| Variable | Contents |
|---|---|
| Master_table | The master table with all 32 columns. |
| sampleType | Cell array with the type of each sample ([Section 5.1](#51-supported-detector-combinations)). |
| qlowQ, IntlowQ, dIntlowQ (and midQ, highQ) | Raw data (nq × nRows). Only for distances that are used. |
| IntlowQSub, dIntlowQSub (and midQ, highQ) | Subtracted normalised arrays (nq × nCurves). Only for used distances. |
| qSAXS, IntSAXS, dIntSAXS, nptsSAXS | Small-angle curves (types SAXS, lowQ, midQ), NaN-padded; nptsSAXS = valid points per sample. |
| qFull, IntFull, dIntFull, nptsFull | Curves that contain highQ (types full, large_angle, lowQ_highQ, highQ), NaN-padded. |

### 7.4 Saving and closing

Click **Save Selected**. The dialog closes automatically on success and the log reports how many files were written (and whether the workspace export was done). If nothing is ticked, or curves are ticked but neither option under Write curves as, the dialog stays open with a warning.

## 8 Step-by-Step Workflow

Follow these steps from raw .dat files to exported merged profiles.

**Step 1 — Organise your files**

- Create the folder structure before opening the software.
- Place all integrated .dat files in a subfolder (default name: Iq).
- Place all raw detector images in a separate subfolder (default name: Images). This is optional — only needed for automatic I0 extraction.
- Image file and .dat file for the same measurement must share the same base name. Example: Iq/buffer_3m.dat and Images/buffer_3m.tiff.

**Step 2 — Configure Settings**

- Launch CurveBuilderGUI and fill in the Settings window.
- Set **Working folder** to the root folder containing your data (Iq and Images inside it).
- Set **Images subfolder** and **Iq subfolder**, or click **Auto-detect both subfolders**.
- Set **Header lines in .dat files** to match your .dat files (23 for pyFAI output).
- Check the default join points SAXS and Full and the image extension. Click OK.

**Step 3 — Build the master table**

- Click **New table**, then **Add row** once per sample.
- **Row 1 = background.** Fill in the filename columns for every distance you measured.
- Fill Sample_name and the filename columns of each sample. Use any combination of lowQ, midQ and highQ; empty or "-" = that distance not used for that row.
- Fill **MeasurementTime_\*** (s) and **SampleThickness_\*** (mm) to normalise; leave at 1 otherwise.
- Leave I0 = 0, SF = 1, Binning = linear, BinNumber = 0, smooth = 0, merging factors = 0.

**Step 4 — Verify with a dry run**

- Click **Process Data** and check the log.
- Fix any "file not found" errors by correcting filenames.
- On success, auto-computed I0 and MF values appear in the table, BinNumber shows each file's point count, and the Plot buttons activate.

**Step 5 — Refine background subtraction, rebinning, and smoothing**

- Click **Plot Single** for each distance. The processed curve should be flat and near zero where the sample does not scatter.
- Click **Edit** beside any problem curve. Adjust SubtractionScalingFactor: reduce if the curve goes negative; increase if background features remain.
- Optionally enter a smaller Number of points (e.g. 100–200) with linear or log Binning, and a Smoothing window (e.g. 5–10).
- Click **Apply All** — the curve and the merged curves update immediately.

**Step 6 — Refine merging**

- Click **Plot Merged**, then **Show Components**. Circles should overlap smoothly at the join ticks.
- Click **M** beside any sample with a poor join. Move the join point into a good overlap region — the MF is recomputed automatically — or enter MF by hand.
- Check samples of type lowQ_highQ with particular care (no q overlap; see 5.1).
- Click **Merged Only** when satisfied.

**Step 7 — Optional: display options**

- Choose nm⁻¹, Å⁻¹ or 2θ in **q units**, and an exponent in **Plot I\*q^n** (e.g. 2 for Kratky).
- Click **Adjust Offsets...** and use +/- to separate overlapping curves vertically; **Auto-fit Y axis** rescales to all visible data. Offsets are kept when you change unit or exponent.

**Step 8 — Export**

- Click **Save / Export**. Enter a Project name (letters, digits, underscores) to prefix all file names.
- Choose the output q unit (nm⁻¹ or Å⁻¹) and tick the outputs you want.
- Under **Write curves as**, tick **All curves in one file**, **One file per curve**, or both.
- Tick **Export to MATLAB workspace** to load the data directly into MATLAB variables.
- Click **Save Selected**. The dialog closes automatically.

## 9 Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Step 2 fails: file not found. | File not at DataFolder/iqSubfolder/filename.dat. | Check the Iq subfolder name in Settings. Filename must have no path and no .dat extension. |
| Log warning "I0 for … left at 0", or I0 values look wrong. | No image, wrong image name, missing PONI / PixelSize lines, or a beam centre outside the image. | Check the Images subfolder and names, or enter I0 by hand. With I0 = 0 the SF is used without I0 correction; processing continues. |
| Log warning "q unit not found in the column header". | The last header line names no q unit (some pyFAI versions write "#{str(dim1_unit):14s} …"). | nm⁻¹ is assumed. If the files are in Å⁻¹, re-integrate or fix the header line to q_A^-1. |
| Error "… has N data points, but the first … file has M". | Files of one detector were integrated with different settings, or Header lines is wrong for one file. | Re-integrate with the same number of points; check Header lines in Settings. |
| "No … background file in row 1" when plotting. | Row 1 has no file name for that detector. | Enter the background file for that detector, then Process Data. |
| Subtracted curve is negative. | SubtractionScalingFactor is too high. | Open the Edit popup and reduce SF. |
| Step at join point in merged curve. | MF computed in a noisy or mismatched region. | Move the join point to a better overlap region (MF is recomputed) or enter MF by hand. |
| Error "join point ... lies outside the ... q-ranges". | Join point below the start of one curve or beyond the end of the other. | Enter a join point inside the overlap of the two distances (0 = Settings default). |
| Log warning "do not overlap ... MF extrapolated". | No common q range at the join (typical for lowQ + highQ). | Inspect with Show Components; set MF by hand if the auto value is off. |
| NaN / greyed fields in M popup. | That join does not exist for this sample type. | Expected. See the table in [Section 6.2](#62-plot-merged--stitching). |
| "2-theta unavailable" warning. | No "# Wavelength:" line in the .dat header. | Use nm⁻¹ or Å⁻¹, or re-integrate with pyFAI so the header contains the wavelength. |
| Plot buttons disabled after editing the table. | A file name or a data setting changed, or a table was loaded or created. | Click Process Data again. |
| "This browser no longer matches the table - change not applied." | The browser is marked outdated: a table was loaded or created, or a file name or data setting changed. | Click Process Data; the browser is refreshed and accepts edits again. |
| Old table loads with missing or old columns. | xlsx saved by an earlier version. | Converted automatically on load ([Section 4.4](#44-loading-master-tables-from-earlier-versions)); check the log message. |
| Curve is not rebinned although Binning is set. | BinNumber equals (or exceeds) the file's point count. | Enter a smaller BinNumber; the default is no rebinning. |
| Refresh image list shows mismatches. | Base names differ between Images/ and Iq/. | Rename files so .dat and image names match exactly. |

# Part 2 — Technical Reference

*Audience: Developers and advanced users.* Code-level descriptions of the functions, struct fields, and algorithms.

## 10 Code Architecture

CurveBuilderGUI is a single MATLAB function containing nested functions. All state lives in struct **S**, initialised by freshState(). S.Master_table is the sole source of truth for parameters. Browser windows register update callbacks; parameter changes trigger immediate live recomputes of the affected sample.

### 10.1 State struct S — key fields

| Field | Type | Set by | Description |
|---|---|---|---|
| S.Master_table | table | GUI / pipeline | All user parameters, file names, I0, SF, rebin, smooth, JP, MF, time, thickness, current. |
| S.nSamples / S.nCurves | int | applyTable | Rows including background / nSamples − 1. |
| S.haslowQ / hasmidQ / hashighQ | logical | step1 | True if at least one row uses that distance. Reset to false by applyTable. |
| S.activelowQ / midQ / highQ | logical[] | step1 | Per-row activity (nSamples × 1). Empty = unknown (before step 1). |
| S.qlowQ, IntlowQ, dIntlowQ | double[] | step2 | Raw data (nqlowQ × nSamples). Exists only when haslowQ. |
| S.wavelength_nm | double | step2 | X-ray wavelength in nm from the first available .dat header; 0 = not found. |
| S.IntlowQSub, dIntlowQSub | double[] | step4 | Normalised subtracted (nqlowQ × nCurves). |
| S.qlowQRebCell{k} (Int…, dInt…) | cell | step4b | Rebinned/smoothed q, I, dI of sample k. Empty when both are off. |
| S.qSAXS, IntSAXS, dIntSAXS | double[] | step5 | Small-angle part (lowQ and/or midQ), NaN-padded (maxLen × nCurves). Empty (0 × nCurves) when neither lowQ nor midQ is used. |
| S.nptsSAXS / S.nptsFull | int[] | step5 | Valid points per sample in qSAXS / qFull. |
| S.qFull, IntFull, dIntFull | double[] | step5 | Curves including highQ, NaN-padded. Exists only when hashighQ. |
| S.slowQArr / smidQArr / shighQArr | logical[] | step5 | Per sample: distance active for sample and background. |
| S.sampleType | cell | step5 | Per sample: full, SAXS, large_angle, lowQ_highQ, lowQ, midQ, highQ or none ([Section 11.12](#1112-sampletype-assignment)). |
| S.browsers / S.tableGen | cell / int | registry | Open curve browsers ([Section 11.13](#1113-state-helpers)) / generation counter; a browser accepts edits only while its generation is current. |
| S.rawStale | logical | GUI | True after a file name or data setting changed since Process Data; row operations then discard the processed data instead of re-using them. |
| S.quietLog | logical | applyTable | Suppresses routine step messages while steps 4–5 rerun after a row change. |

> **Note:** Rebinned cell arrays exist for each distance (lowQ, midQ, highQ). They are created by initRebCells() and filled by rebinSmoothSample(k, det). All processed fields are removed by clearProcessedData() ([Section 11.13](#1113-state-helpers)).

### 10.2 Master table — column reference (32 columns)

| Columns | Type | Default | Role |
|---|---|---|---|
| Sample_name, filename_lowQ/midQ/highQ | char | — | Identity and file lookup. Columns 1–4. |
| I0_lowQ/midQ/highQ | double | 0 | Transmitted beam intensity; 0 = auto-extract. Columns 5–7. |
| SubtractionScalingFactorlowQ/midQ/highQ | double | 1 | Background weighting factor. Columns 8–10. |
| BinninglowQ/midQ/highQ | char | 'linear' | 'linear' or 'log'; uitable drop-down (BIN_CHOICES). Columns 11–13 (BIN_COLS, part of TEXT_COLS). |
| BinNumberlowQ/midQ/highQ | double | 0 | Points after rebinning; 0 = not set (filled with the file's point count by step 2). Columns 14–16. |
| SmoothWindow_lowQ/midQ/highQ | double | 0 | Moving-average window; 0/1 = no smoothing. Columns 17–19. |
| MergingScalingFactorlowQ/highQ | double | 0 | Merge factor; 0 = auto-compute. Columns 20–21. |
| JoinPoint_SAXS/Full | double | cfg value | Join q; 0 = use cfg default. Columns 22–23. |
| MeasurementTime_lowQ/midQ/highQ | double | 1 | Exposure time in s; ≤ 0 treated as 1. Columns 24–26. |
| SampleThickness_lowQ/midQ/highQ | double | 1 | Thickness in mm; ≤ 0 treated as 1. Columns 27–29. |
| AppliedCurrent_lowQ/midQ/highQ | double | 20 | Ring current in mA (stored only). Columns 30–32. |

### 10.3 cfg struct fields

| Field | Default | Used in |
|---|---|---|
| cfg.DataFolder (working folder) | "" | step2_readData, step3_computeI0, onRefreshFiles, export dialog. |
| cfg.iqSubfolder | "Iq" | step2_readData — .dat file paths. |
| cfg.imgSubfolder | "Images" | step3_computeI0, onRefreshFiles — image paths. |
| cfg.nHeaderLines | 23 | readDat(), detectQUnit(), readPONI(), readWavelength(). |
| cfg.pointOfJoining_SAXS | 0.6 | buildSAXSForSample() when JoinPoint_SAXS(i) = 0; new-row default. |
| cfg.pointOfJoining_Full | 6.5 | buildFullForSample() when JoinPoint_Full(i) = 0; new-row default. |
| cfg.imgExt | ".tiff" | step3_computeI0(), onRefreshFiles(). |
| cfg.halfbox | 5 | step3_computeI0() — half-size of the summed pixel box. |
| cfg.exportFolder | "exported" | Default output folder of the export dialog. |
| cfg.outputQUnit | "nm-1" | Default q unit of the export dialog ("nm-1" or "A-1"). |
| cfg.masterTableFile | "" | Path of the .xlsx the table is loaded from and auto-saved to. |

## 11 Pipeline Functions

### 11.1 step1_detectActivity()

Calls isActive(str) = ~isempty(strtrim(str)) &amp;&amp; ~strcmp(strtrim(str),"-") on each filename column. Sets S.active\* and S.has\*. Logs a WARNING if a sample is active but the background is not.

### 11.2 step2_readData()

File paths: fullfile(cfg.DataFolder, cfg.iqSubfolder, [filename, ".dat"]). The array size is taken from the first active file of each distance; every further file is read with readDatChecked(), which stops with a message naming the file when its point count differs. detectQUnit() reads the column-header line; if it contains q_A, q is multiplied by 10 to convert to nm⁻¹; if it names no unit a warning is logged and nm⁻¹ is assumed. Arrays are allocated only when has{det} is true. S.wavelength_nm is read with readWavelength() from the first active file, trying lowQ, then midQ, then highQ until a value is found. Finally fillBinNumbers() replaces every BinNumber ≤ 0 (or NaN) of an active row by filePointCount(row, det).

### 11.3 step3_computeI0()

Runs only for rows with I0 = 0 and calls i0FromImage(filename). Image path: fullfile(cfg.DataFolder, cfg.imgSubfolder, [filename, cfg.imgExt]). Reads the beam centre (poni1, poni2) and pixel size via readPONI(); BC = [floor(poni1/pix)+1, floor(poni2/pix)+1] (row, column). I0 = sum of the (2·halfbox+1)² pixel box centred on BC. A missing image, a missing PONI line or a box outside the image logs a warning and leaves I0 = 0 (SF then used without I0 correction). Results are written into the master table.

### 11.4 normFactor(t, th)

Returns t × th. Values that are not &gt; 0 (0, negative, NaN) are replaced by 1, i.e. treated as "not set".

### 11.5 step4_subtractBackground()

For each active sample i (k = i − 1) and distance, when the background is also active:

```text
nf_s  = normFactor(MeasurementTime(i), SampleThickness(i))
nf_b  = normFactor(MeasurementTime(1), SampleThickness(1))
f     = sfactor(I0_s, I0_b, SF)      % (I0_s/I0_b)*SF if both > 0, else SF
I_sub = I_sample/nf_s - f * I_bg/nf_b
dI_sub = sqrt( (dI_s/nf_s)^2 + (f*dI_b/nf_b)^2 )
```

### 11.6 rebin_smooth_Iq_func(q, I, dI, Nbins, SmoothWindow, LogBins)

Nbins is the row's BinNumber; LogBins is true for Binning = log (default false, i.e. linear).

- Removes non-finite and q ≤ 0 points; sorts by q.
- If 0 &lt; Nbins &lt; numel(q): builds log- or linear-spaced bin edges, computes the bin mean of q and I and propagates dI as sqrt(Σ dI²)/N per bin. Empty log bins inside the data range are filled by spline interpolation; remaining empty bins are dropped.
- If SmoothWindow ≥ 2: applies movmean(…, "omitnan") to I and to dI.

> **Note:** Smoothing applies movmean to dI as well, which keeps the error bars at about their unsmoothed size; a strict propagation for a w-point average would divide them by about √w. The smoothed error bars are therefore conservative (too large).

### 11.7 step4b_rebinSmooth() and rebinSmoothSample(k, det)

step4b_rebinSmooth() calls initRebCells() and then rebinSmoothSample(k, det) for every sample and distance. rebinSmoothSample returns early when the distance is not active for the sample or the background; reads BinNumber{det} and SmoothWindow_{det} via safeCol() and Binning{det} via binIsLog(); clears the cell entry when rebinning is not requested and SmoothWindow &lt; 2; otherwise stores the result of rebin_smooth_Iq_func in S.q{det}RebCell{k} etc.

| Helper | Purpose |
|---|---|
| filePointCount(row, det) | Number of finite q values of that row in S.q{det}; 0 before step 2. |
| rebinRequested(nb, row, det) | True when 0 &lt; nb &lt; filePointCount (or the count is not known yet). |
| binIsLog(T, col, row) | True for Binning = log; false (linear) for anything else or a missing column. |
| normBinning(x) | Returns 'log' for text starting with "log" or a non-zero number, else 'linear'. |
| fillBinNumbers() | Step 2: BinNumber ≤ 0 → filePointCount for every active row; logs the number of entries. |

### 11.8 getRebinnedOrSub(k, det)

Central accessor for processed data. Returns empty arrays when the distance is not used (~S.has{det}) or has no subtracted data. Otherwise returns the rebinned cell when non-empty, else the subtracted column S.Int{det}Sub(:,k) with q from S.q{det}(:,k+1). Used by the merge builders, the browsers, getScaledComponents and the rebinned export.

### 11.9 buildSAXSForSample(k)

slowQ and smidQ are true when the distance is active for sample and background. Data is fetched only for active distances. Then:

- lowQ and midQ: idxlowQ = last lowQ point below JoinPoint_SAXS, idxmidQ = first midQ point above it. If either is empty, an error names the sample. If MFlowQ = 0 it is computed as mean(ImidQ/IlowQ) over the union of q points in ±10-point windows around the join (spline-interpolated); without overlap it is extrapolated at the join q and a warning is logged; if no positive ratio remains, MF = 1 with a warning. Result: [qlowQ(1:idxlowQ); qmidQ(idxmidQ:end)] with the lowQ part × MFlowQ.
- Only lowQ or only midQ: that curve is copied unchanged.
- Neither: nptsSAXS(k) = 0.

### 11.10 buildFullForSample(k)

shighQ requires hashighQ and activity for sample and background. If nptsSAXS(k) &gt; 0 (lowQ and/or midQ present) the highQ curve is joined to the small-angle curve at JoinPoint_Full in the same way (MFhighQ = mean(I_SAXS/IhighQ), applied to the highQ part; error if the join point is outside the data, warning on extrapolation). If there is no small-angle curve, the highQ curve is copied unchanged.

### 11.11 step5_buildMerged()

Allocates qSAXS when haslowQ or hasmidQ (else an empty 0 × nCurves array) and calls buildSAXSForSample for every sample. Allocates qFull when hashighQ — sized for SAXS + highQ when a small-angle distance exists, or for highQ alone otherwise — and calls buildFullForSample; without highQ it removes qFull / IntFull / dIntFull of an earlier run and sets nptsFull to 0. Then assigns sampleType and writes the auto-computed MFs to the table.

### 11.12 sampleType assignment

| sampleType | Condition (slowQ, smidQ, shighQ) | Curve array | Export file |
|---|---|---|---|
| full | lowQ + midQ + highQ | qFull | full_merged |
| SAXS | lowQ + midQ, no highQ | qSAXS | SAXS_merged |
| large_angle | midQ + highQ, no lowQ | qFull | large_angle |
| lowQ_highQ | lowQ + highQ, no midQ | qFull | full_merged |
| lowQ | lowQ only | qSAXS | SAXS_merged |
| midQ | midQ only | qSAXS | SAXS_merged |
| highQ | highQ only | qFull | large_angle |
| none | nothing active (or no background) | — | not shown, not exported |

The type → array mapping ({SAXS, lowQ, midQ} → qSAXS; the rest → qFull) is used identically in onPlotMerged, pushToMergedBrowser, onMergingFactorChanged and the export.

### 11.13 State helpers

| Function | Purpose |
|---|---|
| clearProcessedData() | Removes all raw, subtracted, rebinned and merged arrays and sampleType; resets nq\*, npts\* and wavelength_nm. Called at the start of every Process Data run and by applyTable(). |
| applyTable(T, perm) | Single entry point for changing the table. perm(r) = old row of new row r (0 = new empty row), given by add / delete / move / duplicate / Set as background. With perm and processed data: reindexProcessedData(perm), steps 4, 4b and 5 rerun quietly, refreshOpenBrowsers(). Without perm (load, new table), with S.rawStale set, or on failure: clearProcessedData(), has\* = false, active\* = [], markBrowsersOutdated(), Plot / Save disabled. |
| reindexProcessedData(perm) | Re-orders active{det} and the raw q/Int/dInt columns; drops all arrays of a detector no row uses any more. |
| registerBrowser(kind, det, fn, rowIdx, fig) | Adds an open browser to S.browsers (called by the browser via registerRefreshFn / registerUpdateFn). pruneBrowsers() forgets closed ones. |
| pushToBrowsers(kind, det, k, q, I) | Sends the new curve of sample k to every matching open browser (used by pushToSingleDetBrowser / pushToMergedBrowser). |
| refreshOpenBrowsers() | For each open browser: read its view state (getappdata(fig,"getViewState")), delete it and re-open it with openSingleBrowser / openMergedBrowser and that view state. Bumps S.tableGen. |
| markBrowsersOutdated() | Bumps S.tableGen and adds "[outdated - click Process Data]" to the browser titles. |
| markDataStale() | After a file-name edit or a data-setting change (onSettings) with processed data: sets S.rawStale and calls markBrowsersOutdated(). Cleared by Process Data. |
| guardSF / guardRS / guardMF | Wrap the browser callbacks with the S.tableGen of the moment the browser opened; edits from a browser whose generation is old are rejected with a log message. |
| canLiveSubtract() | True when any Int{det}Sub exists. |
| canLiveMerge() | True when sampleType and qSAXS exist and either qSAXS is non-empty or qFull exists (covers highQ-only runs). |
| rebuildMergedForSample(k) | Calls buildSAXSForSample and, when hashighQ, buildFullForSample. Errors (e.g. an invalid join point) are written to the log. Used by every live-update path. |
| liveRecomputeSample(k) | liveSubtractSample(k) (subtraction + rebin/smooth) followed by rebuildMergedForSample(k). |

### 11.14 getScaledComponents(masterRow)

Returns q and I of each active distance for the component view, from getRebinnedOrSub. MFlowQ is applied to lowQ only when midQ is also active; MFhighQ is applied to highQ only when lowQ or midQ is active — exactly as in the merge builders, so the circles match the merged curve.

## 12 Callback Architecture

### 12.1 getLiveMasterTable()

Nested function returning S.Master_table from the live workspace. Used as @getLiveMasterTable in bgSubInfo and mergeSubInfo. Never use @() S.Master_table — that captures a stale snapshot.

### 12.2 bgSubInfo — Plot Single browser

| Field | Value |
|---|---|
| onChange | guardSF → @onScalingFactorChanged(masterRow, det, newSF), returns false when refused: writes SF, liveRecomputeSample(k), pushes to the single-detector and merged browsers. |
| onRebinSmooth | @onRebinSmoothChanged(masterRow, det, nbins, logBins, window): writes BinNumber (0 → filePointCount), Binning (logBins true → log) and SmoothWindow, rebinSmoothSample(k, det), pushToSingleDetBrowser(k, det), rebuildMergedForSample(k), pushToMergedBrowser(k). |
| getMasterTable | @getLiveMasterTable |
| rowIdx, detector | Master row per browser curve (background first); "lowQ" \| "midQ" \| "highQ". |
| getRawMatrix / getSubMatrix | S.Int{det} / S.Int{det}Sub (full-length, un-rebinned). |
| getRawQMatrix | S.q{det} — un-rebinned q per master row; used by Show All Raw and the Subtract All fallback. |
| getProcessedCells | Per-sample rebinned/smoothed {q, I} cells; used by Subtract All. |
| registerRefreshFn(fn, fig) | registerBrowser('single', det, fn, rowIdx, fig). |
| curveKeys / viewState | Curve labels used to match curves on refresh / view to restore (refresh only). |
| wavelength_nm | S.wavelength_nm, for the 2θ axis. |

### 12.3 mergeSubInfo — Plot Merged browser

| Field | Value |
|---|---|
| onChange | guardMF → @onMergingFactorChanged(masterRow, col, value): writes the value (a join point of 0 becomes the cfg default); for JoinPoint_\* resets the matching MF to 0; rebuildMergedForSample; returns the new curve and pushes it. |
| sampleType, rowIdx | Type and master row of each browser curve. |
| getComponents(masterRow) | @getScaledComponents ([Section 11.14](#1114-getscaledcomponentsmasterrow)). |
| registerUpdateFn(fn, fig) | registerBrowser('merged', '', fn, rowIdx, fig). |
| curveKeys / viewState | Sample names (labels carry the type) / view to restore. |
| defaultJoinSAXS / Full | cfg join defaults, used when a table value is 0. |
| wavelength_nm | S.wavelength_nm, for the 2θ axis. |

The M popup enables Join SAXS / MFlowQ for types {full, SAXS} and Join Full / MFhighQ for {full, large_angle, lowQ_highQ} — the same rule as isMergeApplicable() in the table editor. m_apply_M() compares each field with the table and calls onChange only for changed values.

### 12.4 Master-table edits (onTableCellEdit)

| Edited columns | Action |
|---|---|
| filename_\* | invalidateFromStep(1): data stale, Plot / Save disabled. |
| I0_\*, SubtractionScalingFactor\*, MeasurementTime_\*, SampleThickness_\* | liveRecomputeSample + pushes for that sample; for row 1 (background) for every sample. |
| Binning\*, BinNumber\*, SmoothWindow_\* | rebinSmoothSample + rebuildMergedForSample + pushes. Binning is normalised with normBinning; BinNumber is rounded, ≥ 0, and 0 is replaced by filePointCount once data are read. Row 1 is stored only (the background is not rebinned). |
| MergingScalingFactor\* | rebuildMergedForSample; table refreshed to show an auto-computed value. |
| JoinPoint_\* | Matching MF reset to 0, rebuildMergedForSample, table refreshed. |

Merge columns (20–23) are rejected for rows whose combination does not use them (isMergeApplicable). The table is saved to cfg.masterTableFile after every edit.

## 13 Browser, Units, Offsets, and Component View

### 13.1 x-axis units

The browser stores all curves in nm⁻¹ (q_cell) and converts for display with q_to_x(q), driven by unit_mode (1 = nm⁻¹, 2 = Å⁻¹, 3 = 2θ):

```text
mode 1:  x = q
mode 2:  x = 0.1 * q
mode 3:  x = 2 * asin( min(q*lambda/(4*pi), 1) ) * 180/pi     % lambda = wavelength_nm
```

x_to_q(x, mode) is the inverse. on_unit() refuses mode 3 when wavelength_nm ≤ 0 (warning, previous unit kept), redraws all lines and calls refresh_overlays(). Power-law overlays are kept in display units: their domain is mapped old unit → q → new unit and A is rescaled by (x_new/x_old)ⁿ so the line passes through the same points (exact for nm⁻¹ ↔ Å⁻¹).

### 13.2 Y-axis label

make_ylabel() uses is_norm_view (true for processed data, false after Show All Raw), scale_n and unit_mode:

| View | scale_n | Y-axis label |
|---|---|---|
| Processed | 0 | I (counts s⁻¹ mm⁻¹) |
| Processed, q units | n | I × qⁿ (counts nm⁻ⁿ s⁻¹ mm⁻¹) — Å⁻ⁿ in Å mode |
| Processed, 2θ | n | I × (2θ)ⁿ (counts s⁻¹ mm⁻¹) |
| Raw (Show All Raw) | 0 / n | I (counts) / I × qⁿ (counts nm⁻ⁿ) |

### 13.3 refresh_overlays()

Called after a change of unit or scaling exponent, and after Subtract All in component view. Redraws power-law overlays with the current domain and scale_n, redraws component circles and join ticks (when shown) and clears the crosshair.

### 13.4 Vertical offset system

on_offsets() passes closures to show_offset_widget: baseY(k) = I_cell{k} .\* q_to_x(q_cell{k}).^scale_n (always live), comp_refresh(k), get_comp_showing() and get_comp_handles(). setOffset(k, v) stores v in line_handles(k).UserData.offset and sets YData = baseY(k)·10^v. Every redraw (unit change, q-scaling, live push, Subtract All, Show All Raw) re-applies the stored offset via getOffset(k).

### 13.5 Component view

plotComponentsForCurve(j) gets the scaled components from mergeSubInfo.getComponents and draws them as circles (≤ 200 markers per distance). A SAXS join tick is drawn only when both lowQ and midQ components exist; a Full join tick only when highQ and at least one of lowQ / midQ exist. Handles are stored as gobjects arrays and iterated with for hi = 1:numel(arr).

### 13.6 Show All Raw / Subtract All

Show All Raw takes intensities from getRawMatrix and q from getRawQMatrix, so rebinned curves (shorter q) do not cause a size mismatch. Subtract All uses getProcessedCells (rebinned q and I); its matrix fallback also takes q from getRawQMatrix. Lines are only updated when q and I have equal length.

### 13.7 View state and refresh

get_view_state() returns the window position, unit_mode, scale_n, axis scales and limits, curve keys, visibility, per-curve offsets and comp_showing; the browser stores it as appdata "getViewState". apply_view_state() restores it after the figure is built, matching curves by key. The browser tracks its Edit, M, offset and power-law windows (track_child) and closes them in its DeleteFcn, because they refer to the old row numbers.

## 14 Export — Technical Detail

### 14.1 Project name prefix

pfx = regexprep(projRaw, "[^a-zA-Z0-9_]", "_") + "_" when non-empty, else "". q columns are multiplied by qOutFactor (1 for nm⁻¹, 0.1 for Å⁻¹).

### 14.2 Detector guards and masks

doSave() builds local copies of the per-distance arrays guarded by S.haslowQ / hasmidQ / hashighQ (empty arrays and an all-false activity vector otherwise). Subtracted and rebinned exports use the same sample mask act(2:end) &amp; act(1) — sample and background active. Merged exports select samples with ismember(S.sampleType, types) using the groups of [Section 11.12](#1112-sampletype-assignment).

### 14.3 writeDat(fname, q, I, dI, names, qLabel, forcePerSample)

| Layout | Header | Row |
|---|---|---|
| Shared q (q is a vector, forcePerSample = false) | qLabel Name1 Name1_error ... | q I1 dI1 I2 dI2 ... |
| Per-sample q (q is a matrix, or forcePerSample = true) | q_Name1 Name1 Name1_error q_Name2 ... | q1 I1 dI1 q2 I2 dI2 ... |

Merged files are always written with forcePerSample = true, so a single exported sample has the same layout as several. writeRebinnedDat() always writes the per-sample layout (curves of different length are NaN-padded).

**One file per curve.** doSave() reads the two layout check boxes into perType and perCurve; the combined files are written only when perType is true. When perCurve is true, every curve is passed to the nested writeCurveFile(typeName, sampleName, q, I, dI): file name = pfx + typeName + "_" + sample name, with characters outside [A-Za-z0-9_.-] replaced by "_" and _2, _3, ... appended to names already written in this export (usedNames); rows with a non-finite q (NaN padding of merged curves) are dropped; the file is written by writeDat in the shared-q layout (qLabel, Name, Name_error). typeName is raw_{det}, subtracted_{det}, rebinnedsmoothed_{det}, SAXS_merged, full_merged or large_angle; the sample masks are the same as for the combined files.

### 14.4 Loading old master tables

loadMasterTableFromDisk() runs, in order:

- **migrateDetectorNames(T)** — renames every column containing 3m, 24cm or 8cm to lowQ, midQ or highQ (regexprep with a digit look-behind; "3m" not followed by "m"). A column whose new name already exists is left alone. The number of renamed columns is logged.
- **migrateOldBinColumns(T)** — for each distance: NbinsRebin_{det} → BinNumber{det} via toNumCol() (any column type → double; unreadable, NaN or negative → 0; rounded); LogBins_{det} → Binning{det} = log where LogBins ≠ 0 *and* NbinsRebin &gt; 0, else linear. Old columns are deleted and the conversion is logged. Existing new columns are never overwritten.
- **ensureAllColumns(T)** — adds any missing column with its default (DEFAULT_NUM by column index; Binning 'linear'; join points with the current cfg values).
- **coerceColumnTypes(T)** — converts numeric columns that readtable imported as char or cell, replacing failed conversions with the column default; BinNumber is rounded and clipped to ≥ 0; text columns become cell arrays of char; Binning cells are normalised with normBinning().
- **Column order** — T(:, [TABLE_COLS, extra columns]); columns the user added stay at the end. onAddRow gives new rows an empty value ('' or NaN) in such columns so vertical concatenation works.

## 15 File I/O

### 15.1 readDat(filepath, nHdr)

readmatrix with NumHeaderLines = nHdr. Returns q, I and dI; when the file has only two columns, dI is set to zero.

### 15.2 detectQUnit(filepath, nHdr)

[unit, found] = detectQUnit(...). Reads the last header line (the column header). Returns "A-1" when it contains q_A or q_Angstrom, "nm-1" when it contains q_nm; found = false when it names neither (then "nm-1" is assumed and step2 logs a warning). step2 multiplies q by 10 for "A-1".

### 15.3 readPONI(filepath, nHdr)

Reads the beam centre from the header line `# PONI: p1, p2 m` (metres); NaN when there is none. The pixel size is read from the line containing PixelSize= and accepts both pyFAI styles: `172µm` (micrometres) and `6.800e-05 ... m` (metres; values &lt; 0.01 are taken as metres). Default 172 µm when no PixelSize line is found.

### 15.4 readWavelength(filepath, nHdr)

Scans the header for `# Wavelength: X m` and returns X·10⁹ (nm). Returns 0 when the line is missing or the file cannot be opened.

### 15.5 Input .dat format (pyFAI)

```text
# == pyFAI calibration ==
# Distance Sample to Detector: 0.2737 m
# PONI: 6.862e-02, 6.947e-02 m                         <- line 3
# ...
# Detector ...  PixelSize= 6.800e-05, 6.800e-05 m
# ...
# Wavelength: 1.5413e-10 m                             <- line 16
# ...  (cfg.nHeaderLines lines in total)
#       q_nm^-1             I           sigma
  6.064000e-01    2.182522e+02    1.2e+00
```

### 15.6 onRefreshFiles()

Scans DataFolder/imgSubfolder/ for files matching cfg.imgExt, fills the filename drop-down lists, and cross-checks base names against DataFolder/iqSubfolder/\*.dat in both directions.

### 15.7 safeCol(T, col, row, default)

Returns T.(col)(row) if the column exists, otherwise default. Used in rebinSmoothSample for the BinNumber and SmoothWindow columns.

## 16 Glossary

| Term | Definition |
|---|---|
| S | Main pipeline state struct. |
| S.Master_table | MATLAB table; single source of truth for all parameters (32 columns). |
| k / i | k = sample index (1…nCurves); i = k + 1 = master-table row. |
| nSamples / nCurves | Rows including the background / nSamples − 1. |
| isActive(str) | ~isempty(strtrim(str)) &amp;&amp; ~strcmp(strtrim(str), "-"). |
| sfactor(I0_s, I0_b, SF) | (I0_s/I0_b)·SF if both &gt; 0; else SF. |
| normFactor(t, th) | t × th, with values ≤ 0 replaced by 1. |
| sampleType | Per-sample detector combination: full, SAXS, large_angle, lowQ_highQ, lowQ, midQ, highQ, none. |
| getRebinnedOrSub(k, det) | (q, I, dI) of the rebinned cell if non-empty, else of the subtracted matrix; empty when the distance is not used. |
| rebuildMergedForSample(k) | Rebuilds the merged curves of one sample; errors go to the log. |
| clearProcessedData() | Removes all processed arrays (start of Process Data, table structure changes). |
| getLiveMasterTable() | Returns the live S.Master_table. Never use @() S.Master_table. |
| wavelength_nm | X-ray wavelength in nm from the .dat header; 0 = unknown. |
| unit_mode | Browser x-unit: 1 = nm⁻¹, 2 = Å⁻¹, 3 = 2θ (deg). |
| q_to_x / x_to_q | Browser conversion between q (nm⁻¹) and the displayed x-unit. |
| is_norm_view | Browser flag: true = normalised data (counts s⁻¹ mm⁻¹), false = raw counts. |
| baseY_cb(k) | Closure: I_cell{k} .\* q_to_x(q_cell{k}).^scale_n, always live. |
| pfx | Project-name prefix for exported files (empty = no prefix). |
| perSampleQ | writeDat layout with one q column per sample (q matrix or forcePerSample). |
| q | Scattering vector: q = 4π·sin(θ)/λ, in nm⁻¹ or Å⁻¹. |
| 2θ | Scattering angle: 2θ = 2·arcsin(qλ/4π). |
| lowQ / midQ / highQ | Detector positions: 3 m / 24 cm / 8 cm sample-to-detector distance. Used as the det key ('lowQ', 'midQ', 'highQ') and in all field and column names. |
| BinNumber{det} / Binning{det} | Points after rebinning (0 → file point count) / 'linear' (default) or 'log'. |
| SAXS / WAXS | Small- / wide-angle X-ray scattering. |
| pyFAI | Python azimuthal integration library producing the input .dat files. |

## Impressum

|   |   |
|---|---|
| Software | CurveBuilderGUI — Version 1.6 |
| Purpose | Processing of 1D integrated X-ray scattering curves |
| Author | Dr. Gabor Ersek |
| Requirements | MATLAB; input: 1D curves integrated with pyFAI (.dat files) |
| Contact | Please report problems and suggestions through the issue tracker of the GitHub repository. |
| Manual date | December 2026 |
| License | CurveBuilderGUI is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (file LICENSE in the repository, or https://www.gnu.org/licenses/) for more details. |
