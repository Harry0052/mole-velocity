extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (430x932 has the same aspect ratio as the 1290x2796 output.)

const SIZE := Vector2i(1290, 2796)


func run() -> void:
	await wait_state("HOME")
	await wait(2.6)
	await shot_hires("01_home", SIZE)

	await tap_node("PlayButton")
	await wait_screen("game")
	await tap_node("GoButton")
	var sim: DrillSim = App.current.get("sim")
	App.current.set("autoplay", true)
	await wait_until(func() -> bool: return sim.cell.y >= 9 or sim.dead, 30.0)
	await shot_hires("02_first_dig", SIZE)
	await wait_until(func() -> bool: return sim.fossils.size() >= 1 or sim.dead, 30.0)
	await wait_frames(14)
	await shot_hires("03_breakthrough", SIZE)
	await wait_until(func() -> bool: return App.state == "PLAYING" or sim.dead, 40.0)

	await wait_until(func() -> bool: return sim.depth >= 96 or sim.dead, 120.0)
	await shot_hires("04_clay_beds", SIZE)
	await wait_until(func() -> bool: return (sim.depth >= 200 and sim.next_to_lava()) or sim.depth >= 320 or sim.dead, 240.0)
	await shot_hires("05_deep_basalt", SIZE)
	expect(not sim.dead, "auto-driller alive for the screenshots")

	App.current.set("autoplay", false)
	sim.release()
	await wait_until(func() -> bool: return sim.dead, 120.0)
	await wait_screen("results", 10.0)
	await wait(1.0)
	await shot_hires("06_results", SIZE)

	Save.data["ore"] = maxi(int(Save.data["ore"]), 260)
	Save.data["museum_fossils"] = {"fern": maxi(Progress.fossil_count(Save.data, "fern"), 2), "trilobite": maxi(Progress.fossil_count(Save.data, "trilobite"), 1)}
	Save.data["museum_gems"] = {"quartz": 14, "amber": 9, "emerald": 5, "ruby": 2}
	Progress.grant_due_unlocks(Save.data)
	Progress.set_backdrop(Save.data, "back_emerald")
	Progress.set_centre(Save.data, "trilobite")
	await tap_node("HomeButton")
	await wait_screen("home")
	await tap_node("GarageButton")
	await wait_screen("garage")
	await wait(1.0)
	await shot_hires("07_garage", SIZE)
	App.handle_back()
	await wait_screen("home")
	await tap_node("MuseumButton")
	await wait_screen("museum")
	await wait(1.0)
	await shot_hires("08_museum", SIZE)
