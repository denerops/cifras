-- Alternative for the Shortcuts app:
-- 1) Create a shortcut that runs this script
-- 2) Assign a global keyboard shortcut in Atalhos
-- Requires Mac Cifras.app installed/opened at least once (registers maccifras://)

try
	tell application "Safari"
		if (count of windows) is 0 then error "Nenhuma janela do Safari aberta."
		set theURL to URL of current tab of front window
	end tell

	if theURL does not contain "cifraclub.com" then
		error "A aba atual não é do Cifra Club."
	end if

	set encoded to do shell script "python3 -c 'import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1], safe=\"\"))' " & quoted form of theURL
	open location "maccifras://open?url=" & encoded
on error errMsg
	display notification errMsg with title "Mac Cifras"
end try
