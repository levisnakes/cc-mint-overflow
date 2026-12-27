# Mint Overflow

A CC:Tweaked terminal for sending surplus items through Create 6. A gauge at 137 with a target of 100 requests 37 for disposal. At or below 100 it leaves the item alone. Keep Create's production or restocking setup running to refill shortages.

## Install

    wget https://raw.githubusercontent.com/levisnakes/cc-mint-overflow/main/overflow.lua overflow.lua
    overflow

Use a normal or advanced computer. For automatic startup on a dedicated machine with no existing startup script, run `copy overflow.lua startup.lua`. Live mode survives reboots. Q pauses and exits. Settings, pending orders and the last 30 events live in `/.mint-overflow`.

## Wire it

1. Attach the Factory Controller and a **dedicated Redstone Requester** directly or via enabled wired modems. Link the requester to the same Create logistics network as the gauges. The computer cannot verify the requester's Create network. Keep external redstone off this requester because it retains the last order.
2. Set a receiving Package Frogport's address to **Lava** on your package route. Unpack with a packager into a separate inventory outside the counted storage network. Test with a chest first. Only connect the output to the lava disposal chute once the right items arrive. Check for wildcard routes that could intercept packages.
3. S opens settings. Enter cycles available devices or changes the default address, scan interval or batch cap. First start pins the selected peripheral names. The first enabled gauge pins the Create network. Resetting that network disables all rules.
4. Select an item with arrows and Enter or click its row. Enable overflow. Keep follows the gauge's configured count unless you enter an item amount. For STACKS set the actual stack size (default 64). A blank override restores the default. Check the destination and any custom batch cap. Changes pause automation.
5. B goes back. P then RUN starts, P pauses. L shows recent requests. Start with one cheap item. Example: use a gauge set to 100 items, stock 103 and check for three at the receiver.

## Limits

- Use plain, interchangeable items. Requests use registry IDs and cannot distinguish components like enchantments. Duplicate item gauges, nonpositive keep amounts, fluids, infinite readings, redstone-disabled gauges and unavailable networks do not dispatch. Use fixed targets since the controller does not expose dynamic passive demand through the count field.
- The console requires two eligible scans and tries at most one order per scan, rotating through gauges. Default is 64 items every three seconds, configurable up to 256 per request. Only observed surplus counts. Concurrent withdrawals or stale gauge readings can still cause undershoot.
- WAIT DROP holds further orders for that item until stock reaches the expected post-order amount or lower. Create does not confirm arrival. Production can mask a drop. If stuck, pause production, check the route and make sure no orders are still coming before using Clear wait in the gauge menu. Clearing early risks a second order.
- Tested with simulated peripherals in Lua 5.2. API checked against Mint's Create 6.0.10 and Create Factory Controller 1.2.3. Run `lua test.lua` on desktop Lua for regression checks.
