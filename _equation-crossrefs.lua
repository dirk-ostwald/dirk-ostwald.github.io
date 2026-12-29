-- Pandoc latex_macros can expand the command name in an in-equation
-- renewal after an earlier arraystretch setting. Restore the exact
-- layout command from the source; do not alter the mathematical body.
local function repair_arraystretch(el)
  local corrected, count = el.text:gsub("\\renewcommand{1%.3}{1%.3}", "\\renewcommand{\\arraystretch}{1.3}")
  if count > 0 then el.text = corrected; return el end
end
-- Preserve Quarto equation references for labeled LaTeX equation environments.
local function convert(el)
  if el.format ~= 'tex' and el.format ~= 'latex' then return nil end
  local body = el.text:match('^\\begin{equation}%s*(.-)%s*\\end{equation}$')
  if not body then return nil end
  local id = body:match('\\label{(eq%-[^}]+)}')
  if not id then return nil end
  body = body:gsub('\\label{eq%-[^}]+}%s*', '')
  local content = {pandoc.Math('DisplayMath', body), pandoc.Space(), pandoc.Str('{#' .. id .. '}')}
  if el.t == 'RawBlock' then return pandoc.Para(content) end
  return content
end

-- Serve an image rather than a PDF viewer in HTML. The original PDF is
-- retained for print; matching first-page PNGs are generated from the figures.
local function html_pdf_image(el)
  if FORMAT:match("html") and not el.src:match("^https?://") and el.src:match("%.pdf$") then
    el.src = el.src:gsub("%.pdf$", "-web.png")
  end
  return el
end
return {{RawInline = repair_arraystretch, RawBlock = repair_arraystretch, Math = repair_arraystretch}, {RawInline = convert, RawBlock = convert}, {Image = html_pdf_image}}
