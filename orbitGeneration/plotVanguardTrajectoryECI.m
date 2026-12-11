function fig = plotVanguardTrajectoryECI(durationHours, outputFolder)
%PLOTVANGUARDTRAJECTORYECI Plot saved Vanguard 1 positions in ECI (ICRF).
% Run from orbitGeneration, or add that folder to the MATLAB path:
%   plotVanguardTrajectoryECI              % full saved trajectory
%   plotVanguardTrajectoryECI(2.5)         % first 2.5 hours
%   plotVanguardTrajectoryECI(24, "C:\myPresentation\figures")
% Exports a 400-dpi PNG and a rasterized PDF to preserve Earth transparency.
% Positions in the source CSV are inertial metres; no frame rotation is used.

arguments
    durationHours (1,1) double {mustBePositive} = 24
    outputFolder (1,1) string = ""
end

orbitFolder = fileparts(mfilename('fullpath'));
repoRoot = fileparts(orbitFolder);
csvFile = fullfile(orbitFolder, 'tleFiles', 'propagatedOrbits', ...
    'allOrbits_firstBatchTest.csv');
if outputFolder == ""
    outputFolder = fullfile(repoRoot, 'comparisons', 'presentation');
end

% Read only the columns needed from this multi-satellite file.
opts = detectImportOptions(csvFile, 'TextType', 'string');
opts.SelectedVariableNames = {'CatalogNumber', 'ElapsedTimeSeconds', ...
    'CoordinateFrame', 'X_m', 'Y_m', 'Z_m'};
T = readtable(csvFile, opts);
T = T(T.CatalogNumber == 5, :); % NORAD 5 = Vanguard 1
assert(~isempty(T), 'Vanguard 1 (catalog number 5) was not found.');
assert(all(strcmpi(strtrim(string(T.CoordinateFrame)), 'inertial')), ...
    'Expected inertial coordinates in the source CSV.');
T = sortrows(T, 'ElapsedTimeSeconds');
T = T(T.ElapsedTimeSeconds <= durationHours*3600, :);
assert(height(T) >= 2, 'The requested time window has fewer than two samples.');
r = [T.X_m, T.Y_m, T.Z_m]/1000; % km
assert(all(isfinite(r), 'all'), 'Trajectory contains nonfinite positions.');

fig = figure('Color', 'k', 'Position', [100 100 1200 950], ...
    'InvertHardcopy', 'off', 'Name', 'Vanguard 1 trajectory - ECI');
ax = axes(fig, 'Color', 'k', 'XColor', 'w', 'YColor', 'w', ...
    'ZColor', 'w', 'FontSize', 15, 'LineWidth', 1, ...
    'GridColor', [0.65 0.65 0.65], 'GridAlpha', 0.18);
hold(ax, 'on');

% WGS84-sized reference ellipsoid. Its surface is 90 percent transparent.
% No Earth-fixed map is drawn on this inertial-frame reference Earth.
[xe, ye, ze] = sphere(100);
a = 6378.137; b = 6356.752314245; % km
surf(ax, a*xe, a*ye, b*ze, 'FaceColor', [0.25 0.55 0.85], ...
    'FaceAlpha', 0.10, 'EdgeColor', 'none', 'HandleVisibility', 'off');
% Sparse reference parallels make the transparent globe easy to recognize.
theta = linspace(0, 2*pi, 361);
for latitude = [-60 -30 0 30 60]
    plot3(ax, a*cosd(latitude)*cos(theta), ...
        a*cosd(latitude)*sin(theta), b*sind(latitude)*ones(size(theta)), ...
        'Color', [0.22 0.31 0.40], 'LineWidth', 0.5, ...
        'HandleVisibility', 'off');
end
for longitude = [0 60 120]
    plot3(ax, a*cos(theta)*cosd(longitude), ...
        a*cos(theta)*sind(longitude), b*sin(theta), ...
        'Color', [0.22 0.31 0.40], 'LineWidth', 0.5, ...
        'HandleVisibility', 'off');
end

orbitLine = plot3(ax, r(:,1), r(:,2), r(:,3), ...
    'Color', [1.0 0.78 0.25], 'LineWidth', 1.6);
axis(ax, 'equal');
lim = 1.10*max([a; abs(r(:))]);
xlim(ax, [-lim lim]); ylim(ax, [-lim lim]); zlim(ax, [-lim lim]);
grid(ax, 'on'); box(ax, 'on'); view(ax, 38, 24);
xlabel(ax, 'ECI X (km)'); ylabel(ax, 'ECI Y (km)'); zlabel(ax, 'ECI Z (km)');
spanHours = (T.ElapsedTimeSeconds(end)-T.ElapsedTimeSeconds(1))/3600;
title(ax, sprintf('Vanguard 1 | ECI trajectory | %.1f hours', spanHours), ...
    'Color', 'w', 'FontWeight', 'normal');
legend(ax, orbitLine, {'Trajectory'}, ...
    'TextColor', 'w', 'Color', 'k', 'EdgeColor', [0.35 0.35 0.35], ...
    'Location', 'southoutside', 'Orientation', 'horizontal');
drawnow;

if ~isfolder(outputFolder), mkdir(outputFolder); end
base = fullfile(outputFolder, 'vanguard1_trajectory_eci');
exportgraphics(fig, base + ".png", 'Resolution', 400, 'BackgroundColor', 'black');
exportgraphics(fig, base + ".pdf", 'ContentType', 'image', ...
    'Resolution', 400, 'BackgroundColor', 'black');
fprintf('Plotted %d Vanguard 1 samples (%.1f hours).\n', height(T), spanHours);
fprintf('Saved %s.png\nSaved %s.pdf\n', base, base);
end
