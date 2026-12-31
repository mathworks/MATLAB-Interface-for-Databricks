function vendor = getVendor(options)
    % GETVENDOR Get a Vendor value using a provider chain approach
    %
    % A matlab.databricks.vendor.Vendor enumeration is returned. If a value
    % cannot be determined an empty matlab.databricks.vendor.Vendor is returned.
    % This first non empty value is returned and further checks are skipped.
    %
    % The function will try to determine a vendor in the following order,
    % subject to the associated "try" flag.
    %
    % 1. Check the DATABRICKS_VENDOR environment variable.
    %
    % 2. The Unity Catalog metastore summary REST API will be used, requiring
    %    authentication using the optional authMethod and profileName arguments.
    %
    % Example
    %   v = matlab.databricks.vendor.getVendor()

    %  (c) 2024-2026 MathWorks, Inc.

    arguments
        options.tryEnvironment (1,1) logical = true
        options.tryRESTAPI (1,1) logical = true
        options.authMethod (1,1) matlab.databricks.AuthMethod
        options.profileName string {mustBeTextScalar, mustBeNonzeroLengthText}
        options.verbose (1,1) logical = true
    end

    vendor = matlab.databricks.vendor.Vendor.empty;

    if options.tryEnvironment
        vendor = matlab.databricks.vendor.getVendorFromEnvironment(verbose=options.verbose);
        if ~isempty(vendor)
            return;
        end
    end
    if options.tryRESTAPI
        args = matlab.utils.addArgs(options, ["authMethod", "profileName", "verbose"]);
        vendor = matlab.databricks.vendor.getVendorFromAPI(args{:});
    end
end
