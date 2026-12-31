function link = mdLink(doc)
    % MDLINK Returns an edit link to a toolbox/doc/<file>.md file
    % In deployed mode a path path is returned.
    %
    % Example:
    %   link = matlab.databricks.internal.mdLink("DBConnect")

    % Copyright 2024-2026 The MathWorks, Inc.

    arguments
        doc string {mustBeTextScalar, mustBeNonzeroLengthText}
    end
    docPath = databricksRoot("doc", doc + ".md");
    link = matlab.utils.editLink(docPath);
end
