classdef testGetDefaultSparkVersion < matlab.unittest.TestCase
    % testGetDefaultSparkVersion Unit tests for databricks.internal.cluster.getDefaultSparkVersion
    % DBR 18 uses unified versioning: the package default is "18" and its
    % Spark version key is 18.x-scala2.13.
    %
    % testDefaultAvailableInWorkspace and testCreatedClusterDefaultsTo18 require
    % authentication.

    % Copyright 2026 The MathWorks, Inc.

    methods (TestMethodSetup)
        function testSetup(testCase)
            % Copy of the user settings without defaultDatabricksRuntime so the package default is used
            userSettingsFile = databricks.internal.settings.Settings.getSettingsFileReadPath();
            settings = struct("authMethod", "PAT");
            if isfile(userSettingsFile)
                settings = jsondecode(fileread(userSettingsFile));
            end
            if isfield(settings, "defaultDatabricksRuntime")
                settings = rmfield(settings, "defaultDatabricksRuntime");
            end
            settingsFile = fullfile(testCase.createTemporaryFolder(), "databricks-settings.json");
            writelines(jsonencode(settings), settingsFile);
            testCase.applyFixture(matlab.unittest.fixtures.EnvironmentVariableFixture("DATABRICKS_SETTINGS_FILE", settingsFile));
        end
    end

    methods (Test)
        function testPackageDefaultIs18(testCase)
            testCase.verifyEqual(matlab.databricks.internal.pkgsettings.getPkgSettings(field="defaultDatabricksRuntime"), "18");
        end

        function testReturnsUnified18Key(testCase)
            testCase.verifyEqual(databricks.internal.cluster.getDefaultSparkVersion(checkAvailableVersions=false), "18.x-scala2.13");
        end

        function testDefaultAvailableInWorkspace(testCase)
            available = string(databricks.Cluster.getSparkVersions(authMethod=matlab.databricks.AuthMethod.PAT).key);
            defaultVersion = databricks.internal.cluster.getDefaultSparkVersion(authMethod=matlab.databricks.AuthMethod.PAT);
            testCase.verifyEqual(defaultVersion, "18.x-scala2.13");
            testCase.verifyTrue(ismember(defaultVersion, available), "Default Spark version not offered by the workspace");
        end

        function testCreatedClusterDefaultsTo18(testCase)
            % Create a cluster without specifying a Databricks runtime
            cl = databricks.Cluster(authMethod=matlab.databricks.AuthMethod.PAT);
            cl.cluster_name = "TestClusterDefaultDBR" + string(datetime("now", Format="yyyyMMddHHmmss"));
            cl.setSingleNode();
            cl.create();
            testCase.addTeardown(@() cl.permanentDelete());

            created = databricks.Cluster.findById(cl.cluster_id, authMethod=matlab.databricks.AuthMethod.PAT);
            testCase.verifyEqual(string(created.cluster_name), string(cl.cluster_name));
            testCase.verifyEqual(string(created.spark_version), "18.x-scala2.13");
        end
    end
end
