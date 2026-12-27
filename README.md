# Mint Overflow

A CC:Tweaked terminal for sending surplus items through Create 6. A gauge at 137 with a target of 100 requests 37 for disposal. At or below 100 it leaves the item alone. Keep Create's production or restocking setup running to refill shortages.

## Install

    wget run https://raw.githubusercontent.com/levisnakes/cc-mint-overflow/main/install.lua

Run once from the shell on an **Advanced Computer** for mouse controls. The installer writes /startup.lua and opens it immediately. It backs up a prior Mint Overflow startup when upgrading and leaves unrelated startup scripts alone. An old overflow.lua can stay on disk. Run only one instance.

First use: enable the gauges you want, click Start and confirm. Every subsequent boot resumes automatically, even after Pause or Exit. Disable an individual gauge to keep it off across boots. Changing devices or resetting the network requires Start again. Settings, pending requests and history persist in /.mint-overflow. The computer and logistics blocks must be loaded and running.

## Wire it

1. Attach the Factory Controller and a **dedicated Redstone Requester** directly or via enabled wired modems. Link the requester to the same Create logistics network as the gauges. The computer cannot verify the requester's Create network. Keep external redstone off this requester because it retains the last order.
2. Set a receiving Package Frogport's address to **Lava** on your package route. Unpack with a packager into a separate inventory outside the counted storage network. Test with a chest first. Only connect the output to the lava disposal chute once the right items arrive. Check for wildcard routes that could intercept packages.
3. **Settings** lets you select devices, change the default address, scan interval and batch cap. Start pins the connected devices. Enabling the first gauge pins the network. Resetting the network disables all gauges.
4. **Gauges** lets you filter, page through items and open a gauge. Click Overflow to enable it. Keep follows the gauge's configured count unless you enter a fixed amount. For STACKS set the actual stack size (default 64). Click Default in an editor to remove an override. Changes apply immediately. Pause before changing a live route.
5. **History** shows requests and observed stock changes. Start with a cheap item. Set a gauge to 100, stock 103 and check for three at the receiver.

Keyboard controls on regular computers include arrows and Enter to select, B to return, S for settings, L for history, F to filter, P to start or pause, Tab to cancel a dialog and Q to exit. Type to replace an editor value.

## Limits

- Use plain, interchangeable items. Requests use registry IDs and cannot distinguish components like enchantments. Duplicate item gauges, nonpositive keep amounts, fluids, infinite readings, redstone-disabled gauges and unavailable networks do not dispatch. Use fixed targets since the controller does not expose dynamic passive demand through the count field.
- The console requires two eligible scans and tries at most one order per scan, rotating through gauges. Default is 64 items every three seconds, configurable up to 256 per request. Only observed surplus counts. Concurrent withdrawals or stale gauge readings can still cause undershoot.
- WAIT DROP tracks the highest observed stock after an order. A full batch drop from that peak clears the wait. If production masks the withdrawal and the reading changes, CHECK counts down a 15-second grace period from the first connected scan after the request. The console then recalculates current excess and requires another eligible scan before ordering. Old waits without a starting count get one automatic recheck on upgrade.
- Create does not confirm delivery. A late order can still cause undershoot. If stock never visibly changes, including exact replacement between scans, the console holds the order to avoid repeated disposal. Check the route before using Clear wait.
- Tested with simulated peripherals in Lua 5.2. API checked against Mint's Create 6.0.10 and Create Factory Controller 1.2.3. Run `lua test.lua` on desktop Lua for regression checks.
