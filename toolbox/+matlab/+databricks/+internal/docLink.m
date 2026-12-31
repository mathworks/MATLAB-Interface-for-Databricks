function link = docLink(doc)
    % DOCLINK Returns a HTML or Markdown link to a toolbox/doc file
    % In the case of Markdown in deployed mode a path path is returned.
    %
    % Example:
    %   link = matlab.databricks.internal.docLink("DBConnect");

    % Copyright 2024-2026 The MathWorks, Inc.

    arguments
        doc string {mustBeTextScalar, mustBeNonzeroLengthText}
    end

    docPath = databricksRoot("doc", doc + ".html");
    if isfile(docPath)
        link = matlab.databricks.internal.htmlLink(doc);
    else
        link = matlab.databricks.internal.mdLink(doc);
    end
end
