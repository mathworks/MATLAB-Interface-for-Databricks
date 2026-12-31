function folders = pathFolders()
    % pathFolders Folders to put on the MATLAB path, relative to the toolbox folder
    %
    % One list for addDatabricksPaths (zip and clone installs) and for the
    % packaging, so that both give the same MATLAB path. Folders that don't
    % exist, e.g. Modules/ in a development checkout, are skipped by the caller.
    % Only folders with code that is called by name: examples/ and script/ ship
    % but stay off the path (their files are found with databricksRoot), and so
    % does setup/ (addDatabricksPaths; its callers change into that folder).

    % Copyright 2026 The MathWorks, Inc.

    arguments (Output)
        folders (:,1) string
    end

    folders = [
        % Databricks
        "."
        "config"
        "doc"
        "lib"
        fullfile("lib", "jar")
        % JSONMapper
        fullfile("..", "Modules", "matlab-jsonmapper", "internal")
        % MLFlow
        fullfile("..", "Modules", "matlab-mlflow", "Software", "MATLAB", "app", "functions")
        fullfile("..", "Modules", "matlab-mlflow", "Software", "MATLAB", "app", "system")
        fullfile("..", "Modules", "matlab-mlflow", "Software", "MATLAB", "config")
        % Spark API
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "app", "functions")
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "app", "system")
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "app", "mex")
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "app", "target", "sim_pandas", "sim_pandas")
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "examples")
        fullfile("..", "Modules", "matlab-spark-api", "Software", "MATLAB", "test", "unit")
        fullfile("..", "Modules", "matlab-spark-api", "Documentation")
        ];
end
