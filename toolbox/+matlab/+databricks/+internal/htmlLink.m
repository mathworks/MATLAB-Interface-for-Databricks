function link = htmlLink(doc)
    % HTMLLINK Returns a link to a toolbox/doc/<file>.html file
    %
    % Example:
    %   link = matlab.databricks.internal.htmlLink("DBConnect")

    % Copyright 2024-2026 The MathWorks, Inc.

    arguments
        doc string {mustBeTextScalar, mustBeNonzeroLengthText}
    end
    docPath = databricksRoot("doc", doc + ".html");
    link = matlab.utils.URL2Link(docPath);
end
