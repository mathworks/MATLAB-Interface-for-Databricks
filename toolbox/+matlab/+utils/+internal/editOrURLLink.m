function link = editOrURLLink(baseFileName)
    % EDITORURLLINK Returns and editor link or a HTML link
    % HTML is preferred.
    % Returns a string.
    % Looks in toolbox/doc.
    %
    % Example:
    %   link = matlab.utils.internal.editOrURLLink("InitScripts");

    %  Copyright 2024-2026 The MathWorks, Inc.

    arguments
        baseFileName string {mustBeTextScalar, mustBeNonzeroLengthText}
    end

    docPath = databricksRoot("doc", baseFileName + ".html");
    if isfile(docPath)
        link = matlab.utils.URL2Link(docPath);
    else
        docPath = databricksRoot("doc", baseFileName + ".md");
        if isfile(docPath)
            link = matlab.utils.editLink(docPath);
        else
            link = sprintf("File not found: %s", docPath);
            fprintf(2, "%s\n", link);
        end
    end
end
