"""Keep the two Blender MCP add-ons on separate ports.

'MCP for Blender' (ahujasid, blender_mcp.py) auto-starts on 9876 inside register(),
before any scene is readable, so it ignores its saved port and grabs 9876 ahead of
the official Blender Lab 'MCP' extension (deferred auto-start). This moves it to
9878 and then lets the official server take 9876.
Installed by claude-skills (blender group).
"""
import bpy
from bpy.app.handlers import persistent

LEGACY_PORT = 9878
OFFICIAL_MODULE = "bl_ext.user_default.mcp"
_tries = 0


def _set_scene_ports():
    for scene in bpy.data.scenes:
        if hasattr(scene, "blendermcp_port") and scene.blendermcp_port != LEGACY_PORT:
            scene.blendermcp_port = LEGACY_PORT


def _move_legacy():
    global _tries
    _tries += 1
    srv = getattr(bpy.types, "blendermcp_server", None)
    if srv is None:
        return 0.25 if _tries < 80 else None  # wait up to ~20s for the add-on
    if srv.port != LEGACY_PORT:
        was_running = srv.running
        srv.stop()
        new = type(srv)(port=LEGACY_PORT)
        bpy.types.blendermcp_server = new
        if was_running:
            new.start()
        print(f"mcp_port_split: moved 'MCP for Blender' to port {LEGACY_PORT}")
    try:
        _set_scene_ports()
    except Exception:
        pass
    bpy.app.timers.register(_start_official, first_interval=1.0)
    return None


def _start_official():
    import sys
    mod = sys.modules.get(OFFICIAL_MODULE)
    if mod is None:
        return None
    if not mod.mcp_to_blender_server.is_running():
        mod._State.startup_info_clear()
        mod._autostart_timer()
        print("mcp_port_split: started official MCP server")
    return None


@persistent
def _on_load(_):
    _set_scene_ports()


def register():
    if bpy.app.background:
        return
    bpy.app.timers.register(_move_legacy, first_interval=0.1, persistent=True)
    if _on_load not in bpy.app.handlers.load_post:
        bpy.app.handlers.load_post.append(_on_load)


def unregister():
    if _on_load in bpy.app.handlers.load_post:
        bpy.app.handlers.load_post.remove(_on_load)
