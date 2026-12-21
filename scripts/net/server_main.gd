extends SceneTree
## Dedicated server: rooms of up to Net.MAX_PLAYERS players, relayed by the Net autoload.
## Run with: godot --headless --path . -s res://scripts/net/server_main.gd -- --port 7777
## (Without a window nothing else of the game runs; stop it with Ctrl+C.)


func _initialize() -> void:
	# The autoloads join the tree just after this; and a -s script is compiled before
	# they exist as names, hence the lookup by path.
	await process_frame
	var net: Node = root.get_node("Net")
	var port: int = net.DEFAULT_PORT
	var args := OS.get_cmdline_user_args()
	var at := args.find("--port")
	if at >= 0 and at + 1 < args.size():
		port = int(args[at + 1])
	var error: int = net.start_server(port)
	if error != OK:
		printerr("Cannot listen on port %d (error %d): already in use?" % [port, error])
		quit(1)
