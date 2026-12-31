classdef JDBCConnectionImpl < handle & matlab.mixin.CustomDisplay
    % JDBCConnectionImpl Creates a Database Toolbox connection object
    %
    % The primary role of this class is to construct the connection URL used
    % by the Databricks JDBC driver. Essentially this URL combines a large number
    % of configuration values. This is error prone to construct by hand.
    %
    % The Connection object is stored in the JDBCConnectionImpl's Connection property.
    % By default the class will use the same authentication provider chain as
    % used by the REST API interfaces, see Documentation/Authentication.md.
    %
    % The following optional named arguments can be used to override the values
    % obtained from settings & configuration files and defaults.
    %
    %    Name                       Type      Default
    %    --------------------------------------------
    %    % JDBC Driver configuration
    %    driverClass                string    "com.databricks.client.jdbc.Driver"
    %    jarFilePath                string    Value from databricks-settings.json
    %    useDriverType              char      Must be either 'oss' or 'simba'
    %
    %    % Provide the connection string directly
    %    % connectionURL overrides the complete connection URL value.
    %    connectionURL              string
    %    % connectionURLAppend a value appended to the connection URL.
    %    For OSS driver parameters see: https://raw.githubusercontent.com/databricks/databricks-jdbc/refs/heads/main/src/main/java/com/databricks/jdbc/common/DatabricksJdbcUrlParams.jav
    %    connectionURLAppend        string
    %
    %    % Databricks host and port
    %    % If the DATABRICKS_SERVER_HOSTNAME environment variable value is set it will
    %    % override the host argument. The configuration file host value respects the
    %    % DATABRICKS_HOST environment variable.
    %    host                       string
    %    port                       string    "443"
    %
    %    % Set a schema and catalog
    %    % schema name of the database/schema to use
    %    schema                     string    "default"
    %    % catalog set the Unity Catalog catalog
    %    catalog                    string
    %
    %    % Leading and trailing whitespace is removed from unescaped catalog and schema\
    %    % arguments.
    %    % If a catalog or schema contains a hyphen or space and is not already escaped
    %    % using backticks, the backticks will be added automatically. This does not apply
    %    % if they are named in the SQL statement.
    %
    %    % Set a specific cluster, should be a databricks.Cluster(scalar) or a scalar string/char
    %    cluster                    databricks.Cluster or Cluster Id
    %
    %    % Authentication
    %    % By default the JDBC drivers authentication mechanism is used to
    %    % retrieve tokens for OAuth2 flows.
    %    useDriverAuth              logical   true
    %    % authMethod a matlab.internal.databricks.AuthMethod
    %    % to force a given authentication method default preferred method
    %    % is not used. See: Documentation/Authentication.md
    %    authMethod                 matlab.internal.databricks.AuthMethod    Settings file authMethod value
    %    %  profileName a scalar text name for a profile to be sourced
    %    % from a .databrickscfg file. See: Documentation/Authentication.md
    %    profileName                string    Settings file profileName value
    %
    %    % Oauth2
    %    % Specify an OAuth service provider
    %    OauthService               matlab.internal.databricks.OauthService    matlab.internal.databricks.OauthService.Databricks
    %    % Client Id for OAuth 2.0 authentication, not the OAuthM2M client_id
    %    oauth2ClientId             string    "databricks-sql-jdbc"
    %    % Value for a token that is passed opaquely
    %    passthroughAccessToken     string
    %    % Value for a token that is passed opaquely
    %    passthroughRefreshToken    string
    %    % set the scope used with OAuth flows
    %    scope                      string
    %    % Set the TokenCachePassPhrase argument to a password of your choice.
    %    % This is used for refresh token encryption when using driver based authentication.
    %    % The default is the user's username, this is NOT secure.
    %    TokenCachePassPhrase       string
    %    % Controls caching of tokens when using driver based
    %    % authentication only
    %    enableTokenCache           logical
    %    % cacheFilePath Path used to cache tokens when using the package's authentication only.
    %    % PATs are stored in <home directory>/.databrickscfg by default.
    %    cacheFilePath              string
    %
    %    % httpPath overrides the httpPath portion of the connection URL.
    %    % If the DATABRICKS_HTTP_PATH environment variable is set it overrides the
    %    % argument or derived valued.
    %    httpPath                   string
    %    ssl                        logical   true
    %    thriftTransport            int32
    %
    %    defaultStringColumnLength Sets the maximum number of characters that can be
    %    contained in STRING columns. By default, the columns metadata for Spark does
    %    not specify a maximum length for STRING columns. In a future MATLAB release
    %    this can be used to address string truncation for long strings > 4000
    %    characters in length.
    %    defaultStringColumnLength  int32
    %
    %    % Database Explorer App Data Source
    %    % Prevents automatic creation of a Data Source object
    %    disableSourceCreation      logical   false
    %    % Set a non default name for the DataSource
    %    dataSourceName             string    Databricks-<Cluster Id>
    %
    %    % Write optimization (Simba driver only)
    %    useNativeQuery                 logical   true
    %    enableNativeParameterizedQuery logical   false
    %
    %    % A string text logging level.
    %    logLevel                   string    "0"
    %    % A logical flag to enable more or less feedback,
    %    % default is true.
    %    verbose                    logical   true
    %
    % This class requires the Databricks Simba JDBC driver v2.7.3 and greater,
    % or the Databricks OSS JDBC driver v1.0.7 or greater.
    %
    % This functionality is independent of the Spark.sql() functionality which
    % can also be used to execute SQL commands on Databricks.
    %
    % Call the Connection's close method when the connection is no longer needed.
    % The object's close method will also call the connection's close method.
    % This is also called by the object's delete destructor.
    %
    % If a connection cannot be created an empty database.jdbc.connection is returned
    % in the connection property. If a JDBC Driver Error is returned in the connection's
    % Message property it will be displayed but an error will not be raised directly.
    %
    % Examples:
    %    j = databricks.JDBCConnectionImpl(schema='myDatabaseName');
    %    conn = j.Connection;
    %
    %    j = databricks.JDBCConnectionImpl; % Use default schema/database name: "default"
    %    data = fetch(j.Connection, "SELECT * FROM mycatalog.myschema.mytable LIMIT 10");
    %
    % The connectionURLAppend argument can be used to add further values to the
    % connection URL. It is appended to the constructed value.
    %
    % If using token passthrough an access token obtained by some means is passed
    % as a named (passthroughAccessToken) argument. A corresponding optional passthrough
    % refresh token can be passed using the passthroughRefreshToken argument.
    % Be aware that these tokens will expire. At which point a new connection must
    % be made with new tokens.
    %
    % The priority order for selecting the authentication mechanism is as follows:
    %   1) A connectionURL is provided is is used first.
    %   2) A passthroughAccessToken and optional passthroughRefreshToken is used second.
    %   3) If useDriverAuth is set to false then the package's authentication is used.
    %   4) (Default) The drivers authentication support is used.
    %      If using OAuthU2M the driver authentication is not supported and so the
    %      package's authentication is used.
    %
    % If using PAT authentication with MATLAB on Databricks then a token automatically
    % taken from the user context will not work and PAT value must be provided,
    % and typically updated in the .databrickscfg configuration file.
    %
    % See also: https://docs.databricks.com/en/_extras/documents/Databricks-JDBC-Driver-Install-and-Configuration-Guide.pdf
    %
    % Logging has not been configured or minimized for the OSS driver by default
    % at this point for diagnostic purposes.
    %
    % By default if using a Java version > 8 and the OSS driver is present it will
    % be used.

    % Copyright 2024-2026 The MathWorks, Inc.

    %% Write Performance
    % See: https://github.com/databricks/databricks-jdbc/issues/867
    % By default, the value is true. If set to true, JDBC will execute each statement
    % in the batch using the constructs of the V8 CLI protocol. The parameterized
    % query support of the V8 protocol does not support batch execution. Therefore,
    % each statement of the batch has to be executed individually by JDBC.
    % When EnableNativeParameterizedQuery is set to false, JDBC does not use the
    % parameterized query constructs in the V8 protocol. Instead, it does client-side
    % interpolation of the parameterized query. At the same time, JDBC does a
    % client side optimization to prepare a batch INSERT query

    properties
        Connection database.jdbc.connection
    end

    properties (Hidden)
        ConnectionURL string
        Opts database.options.jdbc.other.SQLConnectionOptions
        JarFilePath string
        DriverClass string
        Id string
        ErrBase string
    end

    methods
        function obj = JDBCConnectionImpl(options)
            arguments
                % JDBC Driver configuration
                options.driverClass string {mustBeTextScalar, mustBeNonzeroLengthText}= "com.databricks.client.jdbc.Driver"
                options.jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.useDriverType char {mustBeMember(options.useDriverType,{'simba','oss'})}

                % Provide the connection string directly
                options.connectionURL string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.connectionURLAppend string {mustBeTextScalar, mustBeNonzeroLengthText}

                % Databricks host and port
                options.host string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.port string {mustBeTextScalar, mustBeNonzeroLengthText} = "443"

                % Set a schema and catalog
                options.schema string {mustBeTextScalar, mustBeNonzeroLengthText} = "default"
                options.catalog string {mustBeTextScalar, mustBeNonzeroLengthText}

                % Set a specific cluster, should be a databricks.Cluster(scalar) or a scalar string/char
                options.cluster {databricks.internal.cluster.mustBeScalarClusterOrId}

                % Authentication
                options.useDriverAuth (1,1) logical = true;
                options.authMethod (1,1) matlab.internal.databricks.AuthMethod
                options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText} = databricks.internal.configurationprofile.ConfigFile.getDefaultProfileName

                % Oauth2
                options.OauthService matlab.internal.databricks.OauthService = matlab.internal.databricks.OauthService.Databricks
                options.oauth2ClientId string {mustBeTextScalar, mustBeNonzeroLengthText} = "databricks-sql-jdbc"
                options.passthroughAccessToken string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.passthroughRefreshToken string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.scope string {mustBeTextScalar}
                % Set the TokenCachePassPhrase argument to a password of your choice.
                % This is used for refresh token encryption when using driver based authentication.
                % The default is the user's username, this is NOT secure.
                options.TokenCachePassPhrase string {mustBeTextScalar, mustBeNonzeroLengthText} = databricks.internal.settings.Settings.getSettingsField("username");
                options.enableTokenCache (1,1) logical
                options.cacheFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}

                options.httpPath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.ssl (1,1) logical = true
                options.thriftTransport (1,1) int32
                options.defaultStringColumnLength (1,1) int32 {mustBePositive, mustBeReal, mustBeFinite}

                % Database Explorer App Data Source
                options.disableSourceCreation (1,1) logical = false
                options.dataSourceName string {mustBeTextScalar, mustBeNonzeroLengthText}

                % Write optimization
                options.useNativeQuery (1,1) logical
                options.enableNativeParameterizedQuery (1,1) logical

                options.logLevel string {mustBeTextScalar, mustBeNonzeroLengthText} = "0"
                options.verbose (1,1) logical = true;

                % Testing support: skip all initialization when true
                options.skipInit (1,1) logical = false
            end

            obj.ErrBase = "DATABRICKS:JDBCConnection";
            if options.skipInit
                return;
            end

            errBase = "DATABRICKS:JDBCConnection";
            id = string.empty;
            warehouseId = string.empty;
            clusterId = string.empty;

            %% Check for datasources conflict, assumes options.schema is populated
            databricks.JDBCConnectionImpl.checkDataSources(options.schema);
            if options.disableSourceCreation && isfield(options, "dataSourceName")
                fprintf(2, "A datasourceName is provided, yet source creation is disabled, skipping creation.\n")
            end

            %% Driver configuration
            [javaVersion, javaFullVersion] = databricks.JDBCConnectionImpl.getJavaVersion();
            if javaVersion < 8
                error(errBase, "Unsupported Java version: %d", javaVersion);
            end

            if isfield(options, "jarFilePath")
                jarFilePath = options.jarFilePath;
            else
                % Resolve the jar file from settings
                jarFilePath = databricks.JDBCConnectionImpl.getDefaultJarFilePath();
                if isempty(jarFilePath) || ~isfile(jarFilePath)
                    error(errBase, "JDBC driver not configured. Run setup or set jarFilePath in databricks-settings.json.");
                end
            end

            % Use one absolute path for the file checks, jar inspection and class path
            jarFilePath = databricks.JDBCConnectionImpl.resolveJarFilePath(jarFilePath);

            % Inspect the jar without loading it.
            jarInfo = databricks.JDBCConnectionImpl.inspectDriverJar(jarFilePath, driverClass=options.driverClass);

            if isfield(options, 'useDriverType')
                % Manual selection of the driver type
                useDriverType = options.useDriverType;
            elseif strlength(jarInfo.driverType) > 0
                useDriverType = char(jarInfo.driverType);
            else
                error(errBase, "Unable to determine if the JDBC driver: %s, is the Databricks OSS or Simba based driver. Specify the driver type using the useDriverType argument.", jarFilePath);
            end

            if javaVersion == 8 && strcmp(useDriverType, 'oss')
                error(errBase, "Java version: %d, does not support the Databricks OSS JDBC driver, upgrade the JVM used by MATLAB or use the Simba based JDBC driver.", javaVersion);
            end

            if jarInfo.requiredJavaVersion > javaVersion
                error(errBase, "The JDBC driver: %s, requires Java %d or later, but MATLAB is using Java %s. Upgrade the JVM used by MATLAB or use a JDBC driver that supports Java %d.", ...
                    jarFilePath, jarInfo.requiredJavaVersion, javaFullVersion, javaVersion);
            end

            if databricks.JDBCConnectionImpl.numberOfClassPathEntries(jarFilePath=jarFilePath) > 1
                error(errBase, "Expected only a single Databricks JDBC driver on the Java class paths.");
            end

            % Put the requested or "best" driver on the dynamic java class path
            if ~databricks.JDBCConnectionImpl.updateJavaclassPath(options.driverClass, jarFilePath, verbose=options.verbose)
                error(errBase, "Unable to configure the Java class path.");
            else
                obj.JarFilePath = jarFilePath;
            end

            driverVersion = databricks.JDBCConnectionImpl.getDriverVersion(driverClass=options.driverClass);
            obj.DriverClass = options.driverClass;

            % If the driver class was already on the class path the requested jar is not
            % loaded, check that the driver in use is the requested one
            if driverVersion.major > 0
                loadedJarFilePath = databricks.JDBCConnectionImpl.getLoadedDriverJar(options.driverClass);
                loadedDriverType = "";
                if strlength(loadedJarFilePath) == 0
                    % The jar location is not available, fall back to comparing driver types
                    if databricks.JDBCConnectionImpl.isOSSDriver()
                        loadedDriverType = "oss";
                    else
                        loadedDriverType = "simba";
                    end
                end
                databricks.JDBCConnectionImpl.checkLoadedDriver(jarFilePath, useDriverType, ...
                    loadedJarFilePath=loadedJarFilePath, loadedDriverType=loadedDriverType, driverClass=options.driverClass);
            end

            if ~databricks.JDBCConnectionImpl.validateDriverVersion(useDriverType, driverVersion, verbose=options.verbose)
                error(errBase, "Driver version validation failed: %s", string(driverVersion));
            end

            databricks.JDBCConnectionImpl.configureSLF4JVerbosity(useDriverType);

            %% Auth Source configuration
            username = "";
            password = "";
            % The authentication provider is created at most once, its values are only held in local variables
            provider = databricks.internal.unifiedauthentication.ProviderImpl.empty;
            authMethodArgs = matlab.internal.utils.addArgs(options, "authMethod");
            if isfield(options, "connectionURL") && strlength(options.connectionURL) > 0
                % Auth is passed completely through connectionURL connection string
                authSrc = "connectionURL";
                if options.verbose
                    fprintf("Authenticating using a provided Connection URL.\n");
                end
            elseif isfield(options, 'passthroughAccessToken') && strlength(options.passthroughAccessToken) > 0
                authSrc = "passthroughToken";
                if options.verbose
                    if isfield(options, 'passthroughRefreshToken')
                        fprintf("Authenticating using a provided passthrough access token and refresh token.\n");
                    else
                        fprintf("Authenticating using a provided passthrough access token.\n");
                    end
                end
            elseif options.useDriverAuth == false
                authSrc = "pkgAuth";
                if options.verbose
                    fprintf("Authenticating using the MATLAB Interface for Databricks packages' authentication support.\n");
                end
            elseif options.useDriverAuth == true
                if ~databricks.internal.isOnDatabricksImpl
                    authSrc = "driverAuth"; % Default case
                    if options.verbose
                        fprintf("Authenticating using the Databricks JDBC driver's built-in authentication support.\n");
                    end
                else
                    provider = databricks.JDBCConnectionImpl.getAuthProvider(options.profileName, authMethodArgs{:});
                    % The driver attempts to open a browser which is not supported
                    if provider.AuthMethod == matlab.internal.databricks.AuthMethod.OauthU2M
                        fprintf("When running on Databricks the Databricks JDBC driver cannot be used with OAuthU2M authentication.\n");
                        fprintf("Using MATLAB Interface for Databricks OAuthU2M flow instead.\n");
                        authSrc = "pkgAuth";
                    else
                        authSrc = "driverAuth"; % Default case
                        if options.verbose
                            fprintf("Authenticating using the Databricks JDBC driver's built-in authentication support.\n");
                        end
                    end
                end
            else
                error(errBase, "Could not determine an authentication flow.\n");
            end

            if strcmp(authSrc, "connectionURL")
                if startsWith(options.connectionURL, "jdbc:databricks://", ignoreCase=true)
                    connectionURL = options.connectionURL;
                    httpPath = extractBetween(lower(connectionURL), "httppath=", ";");
                    f = split(string(httpPath), "/");
                    id = f(end);
                else
                    error(errBase, "Expected connection string to start with: jdbc:databricks://");
                end
            else
                %% Authentication details from the configuration profile
                % Read the profile's authentication method, host and client credentials
                % without authenticating, the driver authenticates unless package auth is used
                if isempty(provider)
                    provider = databricks.JDBCConnectionImpl.getAuthProvider(options.profileName, authMethodArgs{:});
                end
                auth = struct(AuthMethod=provider.AuthMethod, Token="", ...
                    ClientId=string(provider.ClientId), ClientSecret=string(provider.ClientSecret));
                if strcmp(authSrc, "pkgAuth") || ...
                        (provider.AuthMethod == matlab.internal.databricks.AuthMethod.PAT && ~strcmp(authSrc, "passthroughToken"))
                    % Package auth acquires a token, the PAT is the token.
                    % A passthrough token replaces the profile's token, so it is not read.
                    auth.Token = databricks.JDBCConnectionImpl.authenticateProvider(provider);
                    if strcmp(authSrc, "pkgAuth") && options.verbose
                        fprintf("Authentication method: %s, profile: %s\n", string(auth.AuthMethod), provider.Profile.Name);
                    end
                end
                profileHost = string(provider.Host);

                %% Host
                envHost = getenv("DATABRICKS_SERVER_HOSTNAME");
                if ~isempty(envHost)
                    host = string(envHost);
                elseif isfield(options, 'host')
                    host = options.host;
                else
                    host = profileHost;
                end
                if isempty(host) || strlength(host) == 0
                    error(errBase, "Could not determine a host, either a connection string or host value must be provided.");
                end

                %% Scheme
                if startsWith(host, "http", IgnoreCase=true)
                    hostURI = matlab.net.URI(host);
                    hostEncodedAuthority = string(hostURI.EncodedAuthority);
                else
                    hostEncodedAuthority = host;
                end
                connectionURL = "jdbc:databricks://" + hostEncodedAuthority + ":" + options.port + ";";

                %% Schema (must follow port directly if OSS is used Simba requires ConnSchema URL parameter)
                if ~strcmp(useDriverType,"simba")
                    if isfield(options, "schema")
                        if strlength(options.schema) > 0
                            escapedSchema = databricks.JDBCConnectionImpl.escapeUCName(options.schema);
                            connectionURL = connectionURL + "/" + escapedSchema + ";";
                        end
                    else
                        % "default" set by default - should not arise
                        error(errBase, "schema not set.");
                    end
                end

                %% httpPath
                args = matlab.internal.utils.addArgs(options, ["httpPath", "cluster", "profileName"]);
                [httpPath, clusterId, warehouseId] = databricks.JDBCConnectionImpl.getHttpPath(args{:});
                connectionURL = connectionURL + httpPath;

                %% ssl, default is logical true
                connectionURL = connectionURL + "ssl=" + string(num2str(options.ssl)) + ";";

                %% thriftTransport
                if strcmp(useDriverType, 'simba')
                    if isfield(options, "thriftTransport")
                        connectionURL = connectionURL + "thriftTransport=" + string(options.thriftTransport) + ";";
                    end
                end

                %% transportMode
                if strcmp(useDriverType, 'oss')
                    connectionURL = connectionURL + "transportMode=http" + ";";
                end

                %% defaultStringColumnLength truncation workaround support for a future release
                if isfield(options, "defaultStringColumnLength")
                    connectionURL = connectionURL + "DefaultStringColumnLength=" + string(options.defaultStringColumnLength) + ";";
                end

                %% catalog
                if isfield(options, "catalog")
                    escapedCatalog = databricks.JDBCConnectionImpl.escapeUCName(options.catalog);
                    connectionURL = connectionURL + "ConnCatalog=" + escapedCatalog + ";";
                end

                %% Simba requires the schema to be specified as "ConnSchema"
                if isfield(options, "schema") && strcmp(useDriverType, 'simba')
                    escapedSchema = databricks.JDBCConnectionImpl.escapeUCName(options.schema);
                    connectionURL = connectionURL + "ConnSchema=" + escapedSchema + ";";
                end

                %% Proxy
                connectionURL = connectionURL + databricks.JDBCConnectionImpl.getHTTPProxy();

                %% useNativeQuery
                if strcmp(useDriverType, 'simba')
                    if isfield(options, "useNativeQuery")
                        connectionURL = connectionURL + "UseNativeQuery=" + string(int32(options.useNativeQuery)) + ";";
                    else
                        connectionURL = connectionURL + "UseNativeQuery=" + string(int32(true)) + ";";
                    end
                else
                    if isfield(options, "useNativeQuery") && options.verbose
                        fprintf(2, "The UseNativeQuery parameter is supported only by version 2.x of the JDBC driver.\n");
                    end
                end

                %% enableNativeParameterizedQuery
                if strcmp(useDriverType, 'simba')
                    if isfield(options, "enableNativeParameterizedQuery")
                        connectionURL = connectionURL + "EnableNativeParameterizedQuery=" + string(int32(options.enableNativeParameterizedQuery)) + ";";
                    else
                        connectionURL = connectionURL + "EnableNativeParameterizedQuery=" + string(int32(false)) + ";";
                    end
                else
                    if isfield(options, "enableNativeParameterizedQuery") && options.verbose
                        fprintf(2, "The EnableNativeParameterizedQuery parameter is supported only by version 2.x of the JDBC driver.\n");
                    end
                end

                %% Add authentication details
                args = matlab.internal.utils.addArgs(options, ["passthroughAccessToken", "passthroughRefreshToken",...
                    "cacheFilePath", "scope", "OauthService", "oauth2ClientId"...
                    "TokenCachePassPhrase", "profileName"]);
                [authStr, username, password] = databricks.JDBCConnectionImpl.getAuthArgs(authSrc, host, driverVersion, useDriverType, auth, args{:});
                connectionURL = connectionURL + authStr;

                %% UserAgentEntry
                connectionURL = connectionURL + "UserAgentEntry=" + databricks.internal.Object.getUserAgent() + ";";

                %% LogLevel
                connectionURL = connectionURL + "LogLevel=" + options.logLevel + ";";

                %% connectionURLAppend
                if isfield(options, "connectionURLAppend")
                    connectionURL = connectionURL + options.connectionURLAppend;
                end
            end
            % username and password are only held in local variables
            obj.ConnectionURL = connectionURL;
            obj.DriverClass = options.driverClass;
            if strlength(id) > 0
                obj.Id = id;
            elseif strlength(clusterId) > 0
                obj.Id = clusterId;
            elseif strlength(warehouseId) > 0
                obj.Id = warehouseId;
            else
                error(errBase, "Could not determine a cluster or warehouse id.");
            end

            try
                obj.Connection = database(options.schema, username, password, options.driverClass, connectionURL);
                if ~isempty(obj.Connection.Message)
                    fprintf(2, "Error JDBC connection not open, Message:\n%s\n\n", obj.Connection.Message);
                end
                if ~options.disableSourceCreation
                    try
                        args = matlab.internal.utils.addArgs(options, "dataSourceName");
                        obj.Opts = createSourceOpts(obj, args{:});
                    catch MEInner
                        fprintf(2, "Error creating data source, Message:\n%s\n\n", MEInner.message);
                    end
                end
            catch ME
                fprintf(2, "Error creating JDBC connection, Message:\n%s\n\n", ME.message);
            end
        end


        function delete(obj) %#ok<INUSD>
        end


        function close(obj)
            if isprop(obj, 'Connection') && ~isempty(obj.Connection) && isa(obj.Connection, 'database.jdbc.connection')
                obj.Connection.close();
            end
        end


        function dataSourceName = saveSource(obj, options)
            % SAVESOURCE Saves the data source the Data Explorer app UI
            arguments
                obj (1,1) databricks.JDBCConnectionImpl
                options.overwrite (1,1) logical = false
            end

            if isempty(obj.Opts)
                fprintf(2, "Source options were not created when the connection was created, set disableSourceCreation to false.\n");
                dataSourceName = string.empty;
                return;
            end

            if ~options.overwrite
                datasources = listDataSources;
                namesCell = cellstr(datasources.Name');
                if ~isempty(namesCell)
                    if any(contains(namesCell, obj.Opts.DataSourceName))
                        fprintf(2, "A data source exists named: %s, provide an alternative name when creating the connection or set named overwrite argument to true.\n", obj.Opts.DataSourceName);
                        dataSourceName = string.empty;
                        return;
                    end
                end
            end
            dataSourceName = obj.Opts.DataSourceName;
            saveAsDataSource(obj.Opts);
        end


        function opts = createSourceOpts(obj, options)
            % CREATESOURCEOPTS Creates data source options for the JDBC connection
            arguments
                obj (1,1) databricks.JDBCConnectionImpl
                options.dataSourceName {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            if isfield(options, "dataSourceName")
                dataSourceName = options.dataSourceName;
            else
                if contains(lower(obj.ConnectionURL), "/warehouses/")
                    id = extractBetween(lower(obj.ConnectionURL), "/warehouses/", ";");
                else
                    id = extractBetween(lower(obj.ConnectionURL), "sql/protocolv1/o/"+digitsPattern+"/", ";");
                end
                if isempty(id) || strlength(id) == 0
                    dataSourceName = "Databricks-UnspecifiedId";
                else
                    dataSourceName = "Databricks-" + id;
                end
            end
            if isfile(dataSourceName) && ~options.overwrite
                fprintf(2, "File already exists: %s, Remove or use optional overwrite argument.\n", dataSourceName);
                return;
            end

            opts = databaseConnectionOptions("jdbc", "Other");
            opts = setoptions(opts, ...
                'DataSourceName', dataSourceName, ...
                'JDBCDriverLocation', obj.JarFilePath, ...
                'Driver', obj.DriverClass,...
                'URL', obj.ConnectionURL);
        end
    end %methods


    methods (Hidden)
        function tf = copyToken(~)
            % COPYTOKEN Removed, raises an error with migration guidance
            error("DATABRICKS:JDBCConnection:RemovedMethod", ...
                "copyToken has been removed.");
        end


        function [tf, message] = testConnection(~)
            % TESTCONNECTION Removed, raises an error with migration guidance
            error("DATABRICKS:JDBCConnection:RemovedMethod", ...
                "testConnection has been removed. " + ...
                "To check whether the connection is open use: isopen(j.Connection).");
        end
    end


    methods(Static, Hidden)
        function [authStr, username, password] = getAuthArgs(authSrc, host, driverVersion, useDriverType, auth, options)
            % GETAUTHARGS Returns the authentication portion of the connection URL
            % auth is a struct with the authentication details read from the
            % configuration profile, see getAuthProvider:
            %   AuthMethod   - matlab.internal.databricks.AuthMethod
            %   Token        - PAT or access token, "" if not authenticated
            %   ClientId     - OAuth M2M client id
            %   ClientSecret - OAuth M2M client secret
            % Also returns the username and password to pass to the database function.

            arguments
                authSrc string {mustBeTextScalar, mustBeNonzeroLengthText}
                host string {mustBeTextScalar, mustBeNonzeroLengthText}
                driverVersion (1,1) matlab.internal.utils.SemVer
                useDriverType char {mustBeMember(useDriverType,{'simba','oss'})}
                auth (1,1) struct

                options.passthroughAccessToken string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.passthroughRefreshToken string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.cacheFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.scope string {mustBeTextScalar}

                options.OauthService matlab.internal.databricks.OauthService
                options.oauth2ClientId string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.TokenCachePassPhrase string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.enableTokenCache (1,1) logical
                options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            errBase = "DATABRICKS:JDBCConnection";

            username = "";
            password = "";
            if strcmp(authSrc, "passthroughToken")
                authStr = "AuthMech=11;Auth_Flow=0;Auth_AccessToken=" + options.passthroughAccessToken + ";";
                % Add refresh token if present
                if isfield(options, 'passthroughRefreshToken') && strlength(options.passthroughRefreshToken) > 0
                    authStr = authStr + "Auth_RefreshToken=" + options.passthroughRefreshToken + ";";
                end
                username = "token";
                password = options.passthroughAccessToken;

            elseif strcmp(authSrc, "pkgAuth")
                % The provider should be authenticated already
                % and so the token should be configured and ready to passthrough
                switch auth.AuthMethod
                    case matlab.internal.databricks.AuthMethod.PAT
                        if isempty(auth.Token) || strlength(auth.Token) == 0
                            error(errBase, "Personal Access Token is not configured.\n");
                        end
                        authStr = "AuthMech=3" + ";UID=token" + ";PWD=" + auth.Token + ";";
                        username = "token";
                        password = auth.Token;
                        if databricks.internal.isOnDatabricksImpl
                            if strcmp(auth.Token, char(matlab.net.base64decode(getenv('MW_API_TOKEN_B64'))))
                                fprintf("The PAT has the same as the MW_API_TOKEN_B64 environment variable value.\n");
                                fprintf("If this value was derived from the user's context is will not support a JDBC connection.\n");
                                fprintf("An alternative PAT must be provided and typically updated in the .databrickscfg configuration file.\n");
                            end
                        end

                    case {matlab.internal.databricks.AuthMethod.OauthM2M, matlab.internal.databricks.AuthMethod.OauthU2M}
                        if isempty(auth.Token) || strlength(auth.Token) == 0
                            error(errBase, "Access token is not configured.\n");
                        end
                        authStr = "AuthMech=11;Auth_Flow=0;Auth_AccessToken=" + auth.Token + ";";
                        % Add refresh token if present
                        if isempty(auth.AuthMethod)
                            error(errBase, "Authentication method is not configured.\n");
                        end
                        if isfield(options, "cacheFilePath")
                            cacheFilePath = options.cacheFilePath;
                        else
                            cacheFilePath = databricks.internal.unifiedauthentication.OauthImpl.getDefaultCacheFilePath(auth.AuthMethod);
                        end
                        refreshToken = databricks.internal.unifiedauthentication.OauthImpl.getCachedValue(auth.AuthMethod, "refresh_token", host, cacheFilePath=cacheFilePath);
                        if ~isempty(refreshToken) && strlength(refreshToken) > 0
                            authStr = authStr + "Auth_RefreshToken=" + refreshToken + ";";
                        end
                        username = "token";
                        password = auth.Token;

                    otherwise
                        error(errBase, "Unexpected authentication method.");
                end

            elseif strcmp(authSrc, "driverAuth")
                switch auth.AuthMethod
                    case matlab.internal.databricks.AuthMethod.PAT
                        if isempty(auth.Token) || strlength(auth.Token) == 0
                            error(errBase, "Personal Access Token is not configured.\n");
                        end
                        authStr = "AuthMech=3" + ";UID=token" + ";PWD=" + auth.Token + ";";
                        username = "token";
                        password = auth.Token;

                    case matlab.internal.databricks.AuthMethod.OauthM2M
                        authStr = "AuthMech=11" + ";Auth_Flow=1" + ";OAuth2ClientId=" + string(auth.ClientId) + ";OAuth2Secret=" + string(auth.ClientSecret) + ";";

                    case matlab.internal.databricks.AuthMethod.OauthU2M
                        authStr = "AuthMech=11" + ";Auth_Flow=2" + ";";
                        enableTokenCacheArgs = matlab.internal.utils.addArgs(options, "enableTokenCache");
                        enableTokenCache = databricks.JDBCConnectionImpl.getEnableTokenCache(driverVersion, useDriverType, enableTokenCacheArgs{:});
                        authStr = authStr + "EnableTokenCache=" + string(num2str(enableTokenCache)) + ";";
                        if isfield(options, "TokenCachePassPhrase")
                            authStr = authStr + "TokenCachePassPhrase=" + options.TokenCachePassPhrase + ";";
                        end

                    otherwise
                        error(errBase, "Unexpected authentication method.");
                end
            else
                error(errBase, "Unexpected authentication flow.");
            end

            if auth.AuthMethod == matlab.internal.databricks.AuthMethod.OauthM2M || auth.AuthMethod == matlab.internal.databricks.AuthMethod.OauthU2M
                scopeArgs = matlab.internal.utils.addArgs(options, ["scope", "OauthService", "oauth2ClientId", "profileName"]);
                scopeStr = databricks.JDBCConnectionImpl.getScope(auth.AuthMethod, scopeArgs{:});
                authStr = authStr + scopeStr;
            end
        end


        function provider = getAuthProvider(profileName, options)
            % GETAUTHPROVIDER Returns an authentication provider populated from a configuration profile
            % The provider holds the profile's authentication method, host and client
            % credentials. It is not authenticated, see authenticateProvider.
            % The requested authentication method defaults to the authMethod value in
            % the settings file, or Chain if that is not set.
            %
            % The provider holds credentials, keep it in a local variable only.
            %
            % Example:
            %   provider = databricks.JDBCConnectionImpl.getAuthProvider("DEFAULT", authMethod=matlab.internal.databricks.AuthMethod.PAT)

            arguments
                profileName string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.authMethod (1,1) matlab.internal.databricks.AuthMethod
            end

            errId = "DATABRICKS:getAuth";
            if isfield(options, "authMethod")
                authMethod = options.authMethod;
            else
                authMethod = databricks.internal.settings.Settings.getSettingsField('authMethod');
                if isempty(authMethod) || strlength(string(authMethod)) == 0
                    authMethod = matlab.internal.databricks.AuthMethod.Chain;
                end
            end

            provider = databricks.internal.unifiedauthentication.ProviderImpl(requestedAuthMethod=authMethod, ...
                profileName=profileName, enablePopulate=true, enableAuthenticate=false, verbose=true);

            if ~provider.Populated
                error(errId, "Could not read authentication details from configuration profile: %s, using authentication method: %s.", ...
                    profileName, string(authMethod));
            end
            if isempty(provider.AuthMethod)
                error(errId, "Authentication mode not set.");
            end
            switch provider.AuthMethod
                case {matlab.internal.databricks.AuthMethod.PAT, ...
                        matlab.internal.databricks.AuthMethod.OauthM2M, ...
                        matlab.internal.databricks.AuthMethod.OauthU2M}
                    % Supported
                case matlab.internal.databricks.AuthMethod.Chain
                    error(errId, "Chain may be a requested authentication mode but not an actually used mode, as it must invoke another mode.");
                otherwise
                    error(errId, "Unexpected authentication mode: %s.", string(provider.AuthMethod));
            end
            if isempty(provider.Profile.Name) || strlength(provider.Profile.Name) == 0
                error(errId, "Error authenticating using profile: %s, authentication method: %s", profileName, string(authMethod));
            end
        end


        function token = authenticateProvider(provider)
            % AUTHENTICATEPROVIDER Authenticates a populated provider and returns its token
            % For PAT authentication the token is the PAT read from the profile.
            % For OAuth authentication a token is acquired, which may open a browser.
            % Errors if a token cannot be acquired.

            arguments
                provider (1,1) databricks.internal.unifiedauthentication.ProviderImpl
            end

            if ~provider.authenticate()
                error("DATABRICKS:getAuth", "Error authenticating using profile: %s, authentication method: %s", ...
                    provider.Profile.Name, string(provider.AuthMethod));
            end
            token = string(provider.Token);
        end
    end


    methods(Static, Hidden)
        function configureSLF4JVerbosity(driverType)
            % CONFIGURESLF4JVERBOSITY Suppress SLF4J "no providers" warnings from the Simba driver
            % The Simba driver bundles a shaded SLF4J 2.x that can never find a
            % provider, so it prints "No SLF4J providers were found" warnings on
            % first use. Suppress SLF4J's internal (non-error) reporting unless
            % the user has already set the JVM-wide property themselves.

            arguments
                driverType char {mustBeMember(driverType,{'simba','oss'})}
            end

            if strcmp(driverType, 'simba') && ...
                    isempty(java.lang.System.getProperty("slf4j.internal.verbosity"))
                java.lang.System.setProperty("slf4j.internal.verbosity", "ERROR");
            end
        end

        function redacted = redactConnectionURL(url)
            % REDACTCONNECTIONURL Returns a JDBC connection URL with credential values replaced
            % The values of the PWD, password, Auth_AccessToken, Auth_RefreshToken,
            % OAuth2Secret, TokenCachePassPhrase, Auth_JWT_Key_Passphrase, ProxyPwd,
            % CFProxyPwd, SSLKeyStorePwd, SSLTrustStorePassword and SSLTrustStorePwd parameters are
            % replaced with <REDACTED>. Paths and identifiers, such as key file
            % paths and Auth_KID, are not secrets and are left visible.
            % Parameter names are matched case-insensitively, as the drivers do.
            % Brace-quoted values, which may contain semicolons, are redacted in
            % full, for example PWD={a;b} becomes PWD=<REDACTED>. If the brace is
            % never closed, the URL is malformed and everything after the = is
            % redacted, so no part of the secret is shown.
            %
            % Example:
            %   databricks.JDBCConnectionImpl.redactConnectionURL("jdbc:databricks://host:443;PWD=dapi123;")
            %   returns "jdbc:databricks://host:443;PWD=<REDACTED>;"

            arguments
                url string {mustBeTextScalar}
            end

            % Secret-valued properties of the OSS and Simba JDBC drivers. password is an
            % OSS alias for PWD, SSLTrustStorePassword is the OSS name and SSLTrustStorePwd
            % the Simba name for the trust store password. See
            % https://docs.databricks.com/aws/en/integrations/jdbc-oss/properties and the
            % Simba Databricks JDBC Driver Install and Configuration Guide
            secretKeys = ["PWD", "password", "Auth_AccessToken", "Auth_RefreshToken", "OAuth2Secret", ...
                "TokenCachePassPhrase", "Auth_JWT_Key_Passphrase", "ProxyPwd", "CFProxyPwd", ...
                "SSLKeyStorePwd", "SSLTrustStorePassword", "SSLTrustStorePwd"];
            % The value is either brace-quoted, where }} is an escaped brace and
            % semicolons are allowed, or runs to the next semicolon. A brace that
            % is never closed runs to the end of the URL. The alternatives are
            % tried in this order.
            bracedValue = "\{(?:[^}]|\}\})*\}[^;]*";
            unclosedBracedValue = "\{.*";
            plainValue = "[^;]*";
            pattern = "((?:^|;)\s*(?:" + join(secretKeys, "|") + ")\s*=)(?:" + ...
                bracedValue + "|" + unclosedBracedValue + "|" + plainValue + ")";
            redacted = regexprep(url, pattern, "$1<REDACTED>", "ignorecase");
        end

        function out = escapeUCName(in)
            arguments (Input)
                in string {mustBeTextScalar}
            end
            arguments (Output)
                out string {mustBeTextScalar}
            end

            if startsWith(in, "`") && endsWith(in, "`")
                out = in;
            else
                in = strip(in, "both");
                if contains(in, "-") || contains(in, " ")
                    out = "`" + in + "`";
                else
                    out = in;
                end
            end
        end

        function numEntries = numberOfClassPathEntries(options)
            % NUMBEROFCLASSPATHENTRIES Returns number of matching JDBC drivers on the Java class paths
            % Both the static and dynamic paths are checked.
            % An optional jarFilePath can be specified if the driver .jar naming does not
            % match the expected conventions.
            % The check looks for both the OSS and Simba drivers.

            arguments
                options.jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            dynamicP = javaclasspath('-dynamic');
            staticP = javaclasspath('-static');

            simbaNativePattern = "databricks-jdbc-" + digitsPattern(1,10) + "." + digitsPattern(1,10) + "." + digitsPattern(1,10);
            simbaNativePatternCount = sum(contains(dynamicP, simbaNativePattern)) + sum(contains(staticP, simbaNativePattern));
            oosNativePattern = simbaNativePattern + "-oss";
            oosNativePatternCount = sum(contains(dynamicP, oosNativePattern)) + sum(contains(staticP, oosNativePattern));

            if isfield(options, "jarFilePath") && ~contains(options.jarFilePath,simbaNativePattern) ...
                    && ~contains(options.jarFilePath,oosNativePattern)
                %Only check the jar file path if it doesn't match the above
                %patterns, as this would make it count twice
                jarFilePathCount = sum(contains(dynamicP, options.jarFilePath)) + sum(contains(staticP, options.jarFilePath));
            else
                jarFilePathCount = 0;
            end

            jarDir = dir(matlab.internal.databricksRoot("lib", "jar") + filesep + "*Driver*.jar");
            jarDirCount = 0;
            for n = 1:numel(jarDir)
                jName = fullfile(jarDir(n).name, jarDir(n).folder);
                jarDirCount = jarDirCount + sum(contains(dynamicP, jName)) + + sum(contains(staticP, jName));
            end

            numEntries = simbaNativePatternCount + oosNativePatternCount + jarFilePathCount + jarDirCount;
        end


        function tf = isOSSDriver()
            % ISOSSDRIVER Returns true if the OSS JDBC driver is on the Java class path

            try
                u = com.databricks.jdbc.common.util.DriverUtil();
                if strcmp(string(u.getDriverName), "oss-jdbc")
                    tf = true;
                else
                    tf = false;
                end
            catch
                tf = false;
            end
        end


        function tf = updateJavaclassPath(driverClass, jarFilePath, options)
            % UPDATEJAVACLASSPATH Adds the specified jar file to the Java class path
            arguments
                driverClass string {mustBeTextScalar, mustBeNonzeroLengthText}
                jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.verbose (1,1) logical = true
            end

            if exist(driverClass, "class") == 8
                tf = true;
                return;
            end

            if isfile(jarFilePath)
                if options.verbose
                    fprintf("Adding: %s to the Java class path.\n", jarFilePath);
                end
                javaaddpath(jarFilePath)
                if exist(driverClass, "class") == 8
                    tf = true;
                else
                    fprintf(2, "Driver added but not found on Java class path.\n");
                    tf = false;
                end
            else
                fprintf(2, "JDBC driver file not found: %s\n", jarFilePath);
                tf = false;
            end
        end

        function info = inspectDriverJar(jarFilePath, options)
            % INSPECTDRIVERJAR Reads JDBC driver metadata from a jar file without loading it
            % The jar is read as a zip archive, no classes are loaded into the JVM.
            % This allows a driver to be checked even if it was compiled for a newer
            % Java version than the one used by MATLAB.
            %
            % Returns a struct with fields:
            %   driverType          - "oss", "simba", or "" if it cannot be determined
            %   classFileVersion    - Class file major version of the driver class, e.g. 52
            %   requiredJavaVersion - Minimum Java version required to load the driver class, e.g. 8
            %
            % The driver type is determined from the Maven metadata embedded in the jar,
            % falling back to the manifest and package layout.
            % The required Java version is read from the driver class file header,
            % see the Java Virtual Machine Specification section 4.1.
            %
            % Example:
            %   info = databricks.JDBCConnectionImpl.inspectDriverJar("C:\drivers\databricks-jdbc-3.4.3.jar")

            arguments
                jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.driverClass string {mustBeTextScalar, mustBeNonzeroLengthText} = "com.databricks.client.jdbc.Driver"
            end

            errBase = "DATABRICKS:JDBCConnection";
            % Java resolves relative paths against user.dir rather than pwd
            jarFilePath = databricks.JDBCConnectionImpl.resolveJarFilePath(jarFilePath);

            try
                jarFile = java.util.jar.JarFile(char(jarFilePath));
            catch ME
                if isa(ME, "matlab.exception.JavaException")
                    reason = string(ME.ExceptionObject.getMessage());
                    % Some exceptions, e.g. NoSuchFileException, have only the path as
                    % their message, report the exception type instead of repeating it
                    if isempty(reason) || strlength(reason) == 0 || strcmpi(strip(reason), jarFilePath)
                        reason = string(ME.ExceptionObject.getClass().getName());
                    end
                else
                    reason = string(ME.message);
                end
                error(errBase, "Unable to read the JDBC driver file: %s, %s", jarFilePath, reason);
            end
            closeJar = onCleanup(@() jarFile.close());

            hasEntry = @(name) ~isempty(jarFile.getEntry(char(name)));

            % Driver type
            implTitle = "";
            manifest = jarFile.getManifest();
            if ~isempty(manifest)
                title = manifest.getMainAttributes().getValue('Implementation-Title');
                if ~isempty(title)
                    implTitle = string(title);
                end
            end

            if hasEntry("META-INF/maven/com.databricks/databricks-jdbc/pom.properties") ...
                    || implTitle == "databricks-jdbc" || hasEntry("com/databricks/jdbc/")
                info.driverType = "oss";
            elseif hasEntry("META-INF/maven/Spark/SparkJDBC42/pom.properties") ...
                    || hasEntry("com/databricks/client/dsi/")
                info.driverType = "simba";
            else
                info.driverType = "";
            end

            % Class file version of the driver class
            classEntry = jarFile.getEntry(char(replace(options.driverClass, ".", "/") + ".class"));
            if isempty(classEntry)
                error(errBase, "Driver class: %s, not found in the JDBC driver file: %s", options.driverClass, jarFilePath);
            end

            stream = jarFile.getInputStream(classEntry);
            closeStream = onCleanup(@() stream.close());
            header = zeros(1, 8);
            for n = 1:numel(header)
                header(n) = stream.read();
            end
            % Class files start with the magic number 0xCAFEBABE, bytes 7-8 are the major version
            if any(header < 0) || ~isequal(header(1:4), [202 254 186 190])
                error(errBase, "Driver class: %s, in the JDBC driver file: %s, is not a valid Java class file.", options.driverClass, jarFilePath);
            end
            info.classFileVersion = header(7) * 256 + header(8);
            % Class file version 52 is Java 8, 55 is Java 11, etc.
            info.requiredJavaVersion = info.classFileVersion - 44;
        end


        function absPath = resolveJarFilePath(jarFilePath)
            % RESOLVEJARFILEPATH Returns the absolute path of a JDBC driver jar file
            % A relative path is resolved against the current MATLAB folder (pwd).
            % Java resolves relative paths against the JVM's user.dir, which does not
            % change when MATLAB's current folder changes, so paths are made absolute
            % before being passed to Java.
            %
            % Example:
            %   absPath = databricks.JDBCConnectionImpl.resolveJarFilePath("jdbc\DatabricksJDBC42.jar")

            arguments
                jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            if ~isfile(jarFilePath)
                error("DATABRICKS:JDBCConnection", "JDBC driver file not found: %s, current folder: %s", jarFilePath, pwd);
            end
            fileInfo = dir(jarFilePath);
            absPath = string(fullfile(fileInfo(1).folder, fileInfo(1).name));
        end


        function jarFilePath = getLoadedDriverJar(driverClass)
            % GETLOADEDDRIVERJAR Returns the jar file that the loaded JDBC driver class comes from
            % The location is read from the class's code source, so it reflects the
            % driver in use, whether it is on the static or dynamic Java class path.
            % Returns "" if the driver class cannot be loaded or its location is not available.
            %
            % Example:
            %   jarFilePath = databricks.JDBCConnectionImpl.getLoadedDriverJar("com.databricks.client.jdbc.Driver")
            %
            %   jarFilePath =
            %
            %       "C:\drivers\DatabricksJDBC42.jar"
            %
            %   If the driver class is not on the Java class path, "" is returned.

            arguments
                driverClass string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            jarFilePath = "";
            try
                drv = javaObject(driverClass);
                codeSource = drv.getClass().getProtectionDomain().getCodeSource();
                if isempty(codeSource) || isempty(codeSource.getLocation())
                    return;
                end
                jarFilePath = string(java.io.File(codeSource.getLocation().toURI()).getCanonicalPath());
            catch
                jarFilePath = "";
            end
        end


        function checkLoadedDriver(jarFilePath, driverType, options)
            % CHECKLOADEDDRIVER Errors if the loaded JDBC driver is not the requested driver
            % The driver class can only be loaded once per MATLAB session. If it was
            % already on the Java class path, for example from the static class path
            % or a jar added earlier in the session, the requested jar is not loaded
            % and the driver in use may be a different type or version.
            %
            % jarFilePath is the requested absolute jar path and driverType its type.
            % loadedJarFilePath is the jar the loaded driver comes from, see getLoadedDriverJar.
            % If it is not available, loadedDriverType ("oss" or "simba") is compared instead.
            % If neither is available no check is made.

            arguments
                jarFilePath string {mustBeTextScalar, mustBeNonzeroLengthText}
                driverType char {mustBeMember(driverType,{'simba','oss'})}
                options.loadedJarFilePath string {mustBeTextScalar} = ""
                options.loadedDriverType string {mustBeTextScalar} = ""
                options.driverClass string {mustBeTextScalar, mustBeNonzeroLengthText} = "com.databricks.client.jdbc.Driver"
            end

            errId = "DATABRICKS:JDBCConnection:DriverMismatch";
            remedy = "If the loaded driver is on the static Java class path, for example in javaclasspath.txt, remove it and restart MATLAB. Otherwise restart MATLAB to load the requested driver.";

            if strlength(options.loadedJarFilePath) > 0
                % Compare canonical paths, resolving case on Windows, symbolic links and short names
                requested = string(java.io.File(char(jarFilePath)).getCanonicalPath());
                loaded = string(java.io.File(char(options.loadedJarFilePath)).getCanonicalPath());
                if ispc
                    isSame = strcmpi(requested, loaded);
                else
                    isSame = strcmp(requested, loaded);
                end
                if ~isSame
                    error(errId, "The requested JDBC driver: %s, was not loaded because the driver class: %s, is already loaded from: %s. %s", ...
                        jarFilePath, options.driverClass, options.loadedJarFilePath, remedy);
                end
            elseif strlength(options.loadedDriverType) > 0 && ~strcmp(options.loadedDriverType, driverType)
                typeNames = dictionary(["oss", "simba"], ["OSS", "Simba"]);
                error(errId, "The requested JDBC driver: %s, is the Databricks %s driver, but the Databricks %s driver is already loaded. %s", ...
                    jarFilePath, typeNames(string(driverType)), typeNames(options.loadedDriverType), remedy);
            end
        end


        function checkDataSources(schema)
            % CHECKDATASOURCES Checks that schema name does not collide with a saved datasource name
            arguments
                schema string {mustBeTextScalar, mustBeNonzeroLengthText} = "default"
            end

            datasources = listDataSources;
            namesCell = cellstr(datasources.Name');
            if ~isempty(namesCell)
                if any(contains(namesCell, schema))
                    error('DATABRICKS:JDBCConnection', 'An ODBC/JDBC datasource exists with the same name as the database: %s\nAmend the datasource name.', schema);
                end
            end
        end


        function jarFilePath = getDefaultJarFilePath()
            % GETDEFAULTJARFILEPATH Returns the default jar file path for the driver
            % Reads the jarFilePath from the databricks-settings.json file.
            settingsJarPath = databricks.internal.settings.Settings.getSettingsField("jarFilePath");
            if ~isempty(settingsJarPath) && strlength(settingsJarPath) > 0 && isfile(settingsJarPath)
                jarFilePath = char(settingsJarPath);
            else
                jarFilePath = '';
            end
        end


        function version = getDriverVersion(options)
            % GETDRIVERVERSION Returns the driver version as a matlab.internal.utils.SemVer
            % Works with both the Simba and OSS driver.
            % Does not return the patch version, it will always be 0.
            % If the driver is not found on the class path then 0.0.0 is returned.
            % An optional driverClass may be provided.

            arguments
                options.driverClass string {mustBeTextScalar, mustBeNonzeroLengthText} = "com.databricks.client.jdbc.Driver"
            end

            version = matlab.internal.utils.SemVer();
            version.major = 0;
            version.minor = 0;
            version.patch = 0;

            if isfield(options, "driverClass") && ~isempty(options.driverClass) && strlength(options.driverClass) > 0
                if exist(options.driverClass, 'class') ~= 8
                    fprintf(2,'Driver class: %s, not found on the Java classpath.\n', options.driverClass);
                    return;
                else
                    drv = javaObject(options.driverClass);
                    version.major = drv.getMajorVersion();
                    version.minor = drv.getMinorVersion();
                end
            else
                error('DATABRICKS:JDBCConnection','Required driverClass value is not defined.');
            end
        end


        function tf = validateDriverVersion(driverType, version, options)
            % VALIDATEDRIVERVERSION Validates that the driver version meets minimum requirements
            arguments
                driverType string {mustBeMember(driverType,{'simba','oss'})}
                version (1,1) matlab.internal.utils.SemVer
                options.verbose (1,1) logical = true
            end

            if strcmp(driverType, 'simba')
                if version.lt("2.7") % driver does not return the patch version
                    if options.verbose
                        fprintf(2, "Databricks JDBC Simba driver version 2.7 and less than 3.0 is required.\n");
                    end
                    tf = false;
                else
                    tf = true;
                end
            elseif strcmp(driverType, 'oss')
                if version.lt("3.0") % driver does not return the patch version
                    if options.verbose
                        fprintf(2, "Databricks JDBC OSS driver version 3.0 or greater is required.\n");
                    end
                    tf = false;
                else
                    tf = true;
                end
            else
                error('DATABRICKS:JDBCConnection','Unexpected driverType: %s', driverType);
            end
        end


        function enableTokenCache = getEnableTokenCache(driverVersion, driverType, options)
            % GETENABLETOKENCACHE Determines if token caching should be enabled based on driver type and version
            arguments
                driverVersion (1,1) matlab.internal.utils.SemVer
                driverType string {mustBeMember(driverType,{'simba','oss'})}
                options.enableTokenCachePreference (1,1) logical = true
            end

            if strcmp(driverType, 'oss')
                enableTokenCache = options.enableTokenCachePreference;
            elseif strcmp(driverType, 'simba')
                if ~options.enableTokenCachePreference
                    enableTokenCache = false;
                else
                    % A proper semantic version comparison cannot be done because the driver
                    % does not return the patch (3rd) version number.
                    if driverVersion.ge("2.7")
                        if ispc
                            enableTokenCache = true;
                        else
                            fprintf(2, "Disabling token caching on Linux & macOS for JDBC Simba driver versions >= 2.7 and < 2.7.3, as a driver bug workaround.\n");
                            enableTokenCache = false;
                        end
                    else
                        fprintf(2, "Disabling token caching for JDBC Simba driver versions < 2.7.\n");
                        enableTokenCache = false;
                    end
                end
            else
                error('DATABRICKS:JDBCConnection','Unexpected driverType: %s', driverType);
            end
        end


        function [httpPath, clusterId, warehouseId] = getHttpPath(options)
            % GETHTTPPATH Determines the HTTP path for Databricks connection string
            arguments (Input)
                options.httpPath string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText} = databricks.internal.configurationprofile.ConfigFile.getDefaultProfileName
                options.cluster {databricks.internal.cluster.mustBeScalarClusterOrId}
            end
            arguments (Output)
                httpPath string {mustBeTextScalar, mustBeNonzeroLengthText}
                clusterId string
                warehouseId string
            end

            clusterId = string.empty;
            warehouseId = string.empty;
            errBase = "DATABRICKS:JDBCConnection:getHttpPath";

            envHTTPPath = getenv("DATABRICKS_HTTP_PATH");
            if ~isempty(envHTTPPath)
                f = split(string(envHTTPPath), "/");
                httpPath = "httpPath=" + string(envHTTPPath) + ";";
                if contains(envHTTPPath, "/warehouses/")
                    warehouseId = f(end);
                else
                    clusterId = f(end);
                end
            elseif isfield(options, 'httpPath')
                f = split(string(options.httpPath), "/");
                if contains(options.httpPath, "/warehouses/")
                    warehouseId = f(end);
                else
                    clusterId = f(end);
                end
                httpPath = "httpPath=" + options.httpPath + ";";
            else
                % Build the httpPath, only supports cluster mode not warehouse mode
                % Get the org_id
                org_id = databricks.internal.configurationprofile.ConfigFile.getProfileField("org_id", profileName=options.profileName);
                if isempty(org_id) || strlength(org_id) == 0
                    error(errBase+":NOORGID", "org_id not set in: %s", databricks.internal.configurationprofile.ConfigFile.getCfgFilePath());
                end
                %% cluster
                if isfield(options, "cluster")
                    if ischar(options.cluster)
                        clusterId = string(options.cluster);
                    elseif isa(options.cluster, 'databricks.Cluster')
                        if isprop(options.cluster, "cluster_id")
                            clusterId = options.cluster.cluster_id;
                        else
                            error(errBase+":NOCLUSTER", "cluster argument does not have a cluster_id property.");
                        end
                    elseif isStringScalar(options.cluster)
                        clusterId = options.cluster;
                    else
                        error(errBase+":CLUSTERTYPE", "Expected cluster optional argument to be of type char, scalar string or databricks.Cluster.");
                    end
                else
                    clusterId = databricks.internal.configurationprofile.ConfigFile.getProfileField("cluster_id", profileName=options.profileName);
                end
                if isempty(clusterId) || strlength(clusterId) == 0
                    error(errBase+":CLUSTERID", "cluster_id not set in profile: %s, use: updateClusterId('cluster-id-value')", options.profileName);
                end
                httpPath = "httpPath=" + "sql/protocolv1/o/" + org_id + "/" + clusterId + ";";
            end

            if isempty(warehouseId) && isempty(clusterId)
                error(errBase+":NOID", "Expected either a clusterId or warehouseId.");
            end
        end


        function scope = getScope(authMethod, options)
            % GETSCOPE Returns a scope field as a string
            arguments
                authMethod (1,1) matlab.internal.databricks.AuthMethod
                options.scope string {mustBeTextScalar}
                options.OauthService matlab.internal.databricks.OauthService = matlab.internal.databricks.OauthService.Databricks
                options.oauth2ClientId string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            vendorArgs = [{"authMethod", string(authMethod)}, matlab.internal.utils.addArgs(options, "profileName")];

            if ~(authMethod == matlab.internal.databricks.AuthMethod.OauthU2M || authMethod == matlab.internal.databricks.AuthMethod.OauthM2M)
                warning("DATABRICKS:JDBCCONNECTION:GETSCOPE", "Scope value should only be set when using OauthU2M or OauthM2M.");
                scope = "";
                return;
            end

            if isfield(options, "scope")
                scope = "OAuth2ConnAuthAuthscopeKey=" + options.scope + ";";
            else
                switch options.OauthService
                    case matlab.internal.databricks.OauthService.Databricks
                        if authMethod == matlab.internal.databricks.AuthMethod.OauthU2M
                            if strcmp(options.oauth2ClientId, "databricks-sql-jdbc")
                                scope = "OAuth2ConnAuthAuthscopeKey=sql, offline_access;";
                            else
                                if strcmpi(string(matlab.databricks.vendor.getVendor(vendorArgs{:})), "azure")
                                    scope = "OAuth2ConnAuthAuthscopeKey=2ff814a6-3304-4ab8-85cb-cd0e6f879c1d/user_impersonation, offline_access;";
                                else
                                    scope = "OAuth2ConnAuthAuthscopeKey=sql, offline_access;";
                                end
                            end
                        elseif authMethod == matlab.internal.databricks.AuthMethod.OauthM2M
                            if strcmp(options.oauth2ClientId, "databricks-sql-jdbc") % Updated for driver version 2.8.2
                                scope = "OAuth2ConnAuthAuthscopeKey=sql;";
                            else
                                if strcmpi(string(matlab.databricks.vendor.getVendor(vendorArgs{:})), "azure")
                                    scope = "OAuth2ConnAuthAuthscopeKey=2ff814a6-3304-4ab8-85cb-cd0e6f879c1d/.default;";
                                else
                                    scope = "OAuth2ConnAuthAuthscopeKey=sql, offline_access;";
                                end
                            end
                        else
                            scope = "";
                        end

                    case matlab.internal.databricks.OauthService.EntraID
                        scope = "";

                    case matlab.internal.databricks.OauthService.Unspecified
                        scope = "";

                    otherwise
                        error("DATABRICKS:JDBCCONNECTION", "Unexpected OauthService value: %s", options.OauthService);
                end
            end
        end


        function tf = validateCluster(clusterId, options)
            % VALIDATECLUSTER Check the clusters state and Spark version
            arguments
                clusterId string {mustBeTextScalar, mustBeNonzeroLengthText}
                options.verbose (1,1) logical = true
                options.authMethod (1,1) matlab.internal.databricks.AuthMethod
                options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText}
            end

            tf = false; %#ok<NASGU>

            if strlength(clusterId) > 0
                args = matlab.internal.utils.addArgs(options, ["authMethod", "profileName"]);
                cluster = databricks.Cluster.findById(clusterId, args{:});
                if isempty(cluster)
                    if options.verbose
                        fprintf("Cluster: %s, not found.\n", clusterId);
                    end
                    tf = false;
                else
                    if isprop(cluster, 'state')
                        if strcmp(cluster.state, "RUNNING")
                            tf = true;
                        else
                            if options.verbose
                                fprintf("Cluster: %s, not running, state: %s\n", clusterId, cluster.state);
                                fprintf("To try to start the cluster use: databricks.Cluster.findById('%s').start\n", clusterId);
                            end
                            tf = false;
                        end
                    else
                        if options.verbose
                            fprintf("Cluster: %s, state property not found.\n", clusterId);
                        end
                        tf = false;
                    end
                end
            else
                if options.verbose
                    fprintf("Cluster Id not set.\n");
                end
                tf = false;
            end
        end


        function proxyStr = getHTTPProxy()
            % SETHTTPPROXY Sets HTTP proxy environment variables for Python

            % Check if a MATLAB preference is set
            [tf, proxyURI] = matlab.internal.databricks.detectProxy();

            if tf
                proxyStr = "UseProxy=1;";
                proxyStr = proxyStr + "ProxyHost=" + proxyURI.Host + ";";
                proxyStr = proxyStr + "ProxyPort=" + string(proxyURI.Port) + ";";
            else
                proxyStr = "";

                https_proxy = getenv("HTTPS_PROXY");
                http_proxy = getenv("HTTP_PROXY");
                if ~isempty(https_proxy) || strlength(https_proxy) > 0
                    fprintf(2, "A HTTPS_PROXY environment variable is set: %s, however a proxy is not set in MATLAB's settings.\n", https_proxy);
                end
                if ~isempty(http_proxy) || strlength(http_proxy) > 0
                    fprintf(2, "A HTTP_PROXY environment variable is set: %s, however a proxy is not set in MATLAB's settings.\n", http_proxy);
                end
            end
        end


        function [numericVersion, fullVersion] = getJavaVersion()
            % GETJAVAVERSION Get java version in numeric form and string form
            %
            % Uses the result of the java.lang.System.getProperty("java.version") command.
            %
            % For MATLAB's included Java the full version value is: "1.8.0_202"
            %
            % numericVersion is the single digit Java version returned as a double.
            % For Java 1.8 8 is returned otherwise the number preceding the . returned e.g. 17
            %
            % The fullVersion is the output of java.lang.System.getProperty("java.version").
            %
            % If a Java environment is not enabled an error is thrown.
            %
            % Example:
            %   [numericVersion, fullVersion] = databricks.JDBCConnectionImpl.getJavaVersion()
            %
            % See also: jenv and matlab_jenv

            if ~usejava('jvm')
                error('DATABRICKS:JDBCConnection:getJavaVersion', "Java is not enabled in MATLAB.")
            end

            try
                fullVersion = string(java.lang.System.getProperty("java.version"));
            catch ME
                error('DATABRICKS:JDBCConnection:getJavaVersion', "Unable to get Java version");
            end

            if startsWith(fullVersion, "1.8.")
                numericVersion = 8;
            else
                numStr = extractBefore(fullVersion, ".");
                if isempty(numStr) || strlength(numStr) == 0
                    error('DATABRICKS:JDBCConnection:getJavaVersion', "Expected version value to start with a number, found: %s", fullVersion);
                end
                numericVersion = double(string(numStr));
            end
        end
    end


    methods(Access = protected)
        function groups = getPropertyGroups(obj)
            % GETPROPERTYGROUPS Customize the display of JDBCConnection objects
            % Redacts sensitive information from the connection URL. Only the
            % display is redacted, the ConnectionURL property holds the full URL.
            if isscalar(obj)
                groups = getPropertyGroups@matlab.mixin.CustomDisplay(obj);
                if ~isempty(obj.ConnectionURL)
                    groups.PropertyList.ConnectionURL = databricks.JDBCConnectionImpl.redactConnectionURL(obj.ConnectionURL);
                end
            else
                % Nonscalar case: call superclass method
                groups = getPropertyGroups@matlab.mixin.CustomDisplay(obj);
            end
        end %function
    end %methods
end
