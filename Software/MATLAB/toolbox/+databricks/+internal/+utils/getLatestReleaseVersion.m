function [version, htmlUrl] = getLatestReleaseVersion(apiUrl, options)
    % getLatestReleaseVersion Return the latest published GitHub release version
    % Queries the GitHub REST API releases/latest endpoint and returns the
    % release tag as a semantic version string, with any leading "v" removed,
    % and the URL of the release page. Draft and prerelease releases are ignored.
    %
    % If the API call fails, e.g. the unauthenticated rate limit of 60
    % requests/hour per IP is exceeded, the github.com releases/latest page is
    % requested instead. That page is not subject to the API rate limit and
    % redirects to .../releases/tag/<tag>, from which the tag is read.
    %
    % Errors if neither request succeeds.
    %
    % Example:
    %   [v, url] = databricks.internal.utils.getLatestReleaseVersion( ...
    %       "https://api.github.com/repos/<owner>/<repo>/releases/latest");
    %
    %   % Skip the API and only use the github.com redirect
    %   v = databricks.internal.utils.getLatestReleaseVersion(apiUrl, useApi=false);

    % Copyright 2026 The MathWorks, Inc.

    arguments (Input)
        apiUrl string {mustBeTextScalar, mustBeNonzeroLengthText}
        options.useApi (1,1) logical = true
        options.timeout (1,1) double {mustBePositive} = 7
    end
    arguments (Output)
        version (1,1) string
        htmlUrl (1,1) string
    end

    if options.useApi
        try
            [tag, htmlUrl] = fromApi(apiUrl, options.timeout);
        catch
            [tag, htmlUrl] = fromRedirect(apiUrl, options.timeout);
        end
    else
        [tag, htmlUrl] = fromRedirect(apiUrl, options.timeout);
    end

    version = erase(tag, "v");   % "v8.0.2" -> "8.0.2"
end


function [tag, htmlUrl] = fromApi(apiUrl, timeout)
    % FROMAPI Read tag_name and html_url from the GitHub REST API
    release = webread(apiUrl, weboptions('Timeout', timeout));
    tag = string(release.tag_name);
    htmlUrl = string(release.html_url);
end


function [tag, htmlUrl] = fromRedirect(apiUrl, timeout)
    % FROMREDIRECT Read the tag from the github.com releases/latest redirect
    % https://api.github.com/repos/<owner>/<repo>/releases/latest ->
    % https://github.com/<owner>/<repo>/releases/latest which redirects to
    % https://github.com/<owner>/<repo>/releases/tag/<tag>
    pageUrl = replace(apiUrl, "://api.github.com/repos/", "://github.com/");
    httpOpts = matlab.net.http.HTTPOptions('MaxRedirects', 0, 'ConnectTimeout', timeout);
    response = send(matlab.net.http.RequestMessage, pageUrl, httpOpts);

    locationField = response.getFields('Location');
    if isempty(locationField)
        error("databricks:getLatestReleaseVersion:noRedirect", ...
            "No release redirect returned from: %s", pageUrl);
    end
    htmlUrl = string(locationField.Value);
    tag = extractAfter(htmlUrl, "/releases/tag/");
    if ismissing(tag) || strlength(tag) == 0
        error("databricks:getLatestReleaseVersion:noTag", ...
            "Unable to determine release tag from: %s", htmlUrl);
    end
end
