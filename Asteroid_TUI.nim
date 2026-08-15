import illwill, os, strutils, osproc, sequtils

type
  Screen = enum
    Instances, Packs, Accounts, Console, Settings
  Instance = object
    name: string
    version: string
    path: string

var gInstances: seq[Instance] = @[]
var gLogs: seq[string] = @["Welcome to Asteroid TUI", "Scanning instances folder..."]

proc scanInstances(): seq[Instance] =
  result = @[]
  let base = "instances"
  if not dirExists(base):
    createDir(base)
    gLogs.add("Created./instances folder")
    return
  for kind, path in walkDir(base):
    if kind == pcDir:
      let name = lastPathPart(path)
      # Try to read version from instance.json or just show folder
      var ver = "unknown"
      let jsonPath = path / "minecraft" / "version.json"
      if fileExists(path / "version.txt"):
        ver = readFile(path / "version.txt").strip()
      result.add(Instance(name: name, version: ver, path: path))
  if result.len == 0:
    # Fake data for first run
    result = @[
      Instance(name: "SkyFactory 4", version: "4.2.2 / 1.12.2", path: ""),
      Instance(name: "All The Mods 9", version: "0.2.53 / 1.20.1", path: ""),
      Instance(name: "Fabulously Optimized", version: "6.3.1 / 1.21.1", path: "")
    ]

proc launchInstance(inst: Instance) =
  gLogs.add("Launching " & inst.name & "...")
  if inst.path == "":
    gLogs.add("-> This is a demo instance, no files found")
    return
  # Real launch command - edit ram as needed
  let javaArgs = @["-Xmx4G", "-Xms1G", "-jar", inst.path / "minecraft.jar"]
  try:
    # Deinit illwill to show java output
    illwillDeinit()
    showCursor()
    echo "\n=== Launching " & inst.name & " ==="
    echo "Running: java " & javaArgs.join(" ")
    # This will block until minecraft closes
    let p = startProcess("java", args=javaArgs, options={poUsePath, poParentStreams})
    let exitCode = p.waitForExit()
    echo "\n=== Game closed with code " & $exitCode & " ==="
    echo "Press ENTER to return to Asteroid..."
    discard readLine(stdin)
    illwillInit(fullscreen=true)
    hideCursor()
  except OSError as e:
    gLogs.add("Failed to launch: " & e.msg)
    illwillInit(fullscreen=true)
    hideCursor()

proc main() =
  illwillInit(fullscreen=true)
  hideCursor()
  gInstances = scanInstances()
  gLogs.add("Found " & $gInstances.len & " instances")

  var tb = newTerminalBuffer(terminalWidth(), terminalHeight())
  var currentScreen: Screen = Instances
  var selectedIdx = 0
  var scrollOffset = 0

  while true:
    # Handle resize
    if tb.width!= terminalWidth() or tb.height!= terminalHeight():
      tb = newTerminalBuffer(terminalWidth(), terminalHeight())

    tb.clear()

    # --- Header ---
    tb.setBackgroundColor(bgBlack)
    tb.setForegroundColor(fgWhite, true)
    tb.write(1, 0, " ASTEROID ".repeat(3))

    # --- Sidebar ---
    let screens = [Instances, Packs, Accounts, Console, Settings]
    for i, scr in screens:
      let y = 2 + i
      let label = case scr
        of Instances: " [I] Instances "
        of Packs: " [P] Packs "
        of Accounts: " [A] Accounts "
        of Console: " [C] Console "
        of Settings: " [S] Settings "

      if scr == currentScreen:
        tb.setBackgroundColor(bgBlue)
        tb.setForegroundColor(fgWhite, true)
      else:
        tb.setBackgroundColor(bgBlack)
        tb.setForegroundColor(fgWhite)
      tb.write(1, y, label)

    tb.setBackgroundColor(bgBlack)
    tb.setForegroundColor(fgYellow)
    tb.write(1, 10, " Q: Quit Enter: Launch")
    tb.write(1, 11, " ↑↓: Navigate Tab: Switch")

    # --- Main Content ---
    let contentX = 22
    tb.setBackgroundColor(bgBlack)
    tb.setForegroundColor(fgWhite, true)
    tb.drawVertLine(contentX-1, 0, tb.height-1)

    case currentScreen
    of Instances:
      tb.write(contentX, 1, "Your Instances (" & $gInstances.len & ")", fgCyan)
      tb.drawHorizLine(contentX, contentX+40, 2)

      for idx in 0..<gInstances.len:
        if idx < scrollOffset: continue
        if idx >= scrollOffset + tb.height - 5: break
        let y = 3 + (idx - scrollOffset)
        let inst = gInstances[idx]
        if idx == selectedIdx:
          tb.setBackgroundColor(bgWhite)
          tb.setForegroundColor(fgBlack)
          tb.write(contentX, y, " > " & inst.name.alignLeft(25) & " " & inst.version)
        else:
          tb.setBackgroundColor(bgBlack)
          tb.setForegroundColor(fgWhite)
          tb.write(contentX, y, " " & inst.name.alignLeft(25) & " " & inst.version, fgWhite)

    of Console:
      tb.write(contentX, 1, "Console / Logs", fgCyan)
      tb.drawHorizLine(contentX, contentX+40, 2)
      for i, log in gLogs:
        if i >= tb.height - 5: break
        tb.setForegroundColor(fgWhite)
        tb.write(contentX, 3+i, log)

    of Packs:
      tb.write(contentX, 1, "Modpack Browser (WIP)", fgCyan)
      tb.write(contentX, 3, "This would query Modrinth API:", fgWhite)
      tb.write(contentX, 5, "- Search packs", fgWhite)
      tb.write(contentX, 6, "- Download + unzip to instances/", fgWhite)
      tb.write(contentX, 8, "Press Enter to simulate download...", fgYellow)

    else:
      tb.write(contentX, 1, $currentScreen & " - Coming soon", fgCyan)

    tb.display()

    let key = getKey()
    case key
    of Key.Q, Key.Escape:
      break
    of Key.I: currentScreen = Instances
    of Key.P: currentScreen = Packs
    of Key.A: currentScreen = Accounts
    of Key.C: currentScreen = Console
    of Key.S: currentScreen = Settings
    of Key.Tab:
      currentScreen = Screen((currentScreen.ord + 1) mod 5)
    of Key.Up:
      selectedIdx = max(0, selectedIdx - 1)
      if selectedIdx < scrollOffset: scrollOffset = selectedIdx
    of Key.Down:
      selectedIdx = min(gInstances.high, selectedIdx + 1)
      if selectedIdx >= scrollOffset + tb.height - 5:
        scrollOffset = selectedIdx - tb.height + 6
    of Key.Enter:
      if currentScreen == Instances and gInstances.len > 0:
        launchInstance(gInstances[selectedIdx])
        # Refresh buffer after returning from game
        tb = newTerminalBuffer(terminalWidth(), terminalHeight())
      elif currentScreen == Packs:
        gLogs.add("Downloading pack... (stub)")
        currentScreen = Console
    else: discard

    sleep(16) # ~60fps, same as your ImGui render loop

  illwillDeinit()
  showCursor()
  echo "Asteroid closed. See you next time!"

main()
