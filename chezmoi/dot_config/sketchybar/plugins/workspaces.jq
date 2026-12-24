# Match focus before deduplicating windows so any window can select its app.
def app_id: (.bundle_id | select(. != "")) // .app_name;
def focused_window:
  if .is_active then
    first(.windows[] | select($front != "" and .app_name == $front))
    // first(.windows[] | select(.is_focused))
    // null
  else null end;

[sort_by(.index)[]
 | select(.name | test("^[1-9]$"))
 | select(.is_active or (.windows | length > 0))
 | focused_window as $focus
 | (.windows | map(app_id | strings | select(length > 0)) | unique) as $apps
 | ($focus.app_name // $front) as $name
 | (if $name != "" then $focus | app_id | strings | @uri else null end // null) as $key
 # Keep a non-empty field for Bash's tab-separated read when no app is focused.
 | [.name, .is_active, ($key // "-"), (if $key == null then "-" else $name end),
    ($apps[] | (@uri, .))]
 | @tsv]
| join("\n")
