# CPR Standalone

The CPR half of the LVR CPR exercise as a stand-alone run. Everything about the
low-voltage rescue (kit check, hazard assessment, isolation, breaking contact,
extraction) is gone; the exercise starts with the casualty already on the floor
and clear of any hazard.

## What a run looks like

1. **Opening brief** (`scripts/ui/cpr_brief.gd`): scenario, controls, Begin.
   Untimed. `SimState.begin_exercise()` starts the clock.
2. **Primary survey, already at the casualty.** Begin enters the phase and opens
   the treatment menu, so the trainee starts in the CPR camera view with the
   body pointers up (`main.gd::_on_phase_changed`).
3. The existing CPR spine, unchanged: response, choice card (call for help /
   perform CPR), radio, airway, breathing check, airway inspect, pulse check,
   compressions, chest exposed, AED, pads, shock, second set, signs of life,
   recovery position, injury survey, handover, debrief.

## What changed

- `SimState` phases: Briefing, Primary Survey, Resuscitation, Recovery, Debrief.
- `resources/procedures/cpr_procedure.tres` (was `lvr_cpr_procedure.tres`): 15
  steps. Removed: kit, PPE, torch, hazard, panel, reassess, sign, crook,
  contact, drag, supply isolation, and the fire check.
- `Casualty`: shock, contact, hook, drag removed. `lay_out_for_cpr()` snaps the
  fall clip's last frame, then moves/aligns the body onto `CprAnchor` using the
  same bone-based alignment the drag used, so every CPR anchor still lines up.
- `RoomProps` binds the radio (this was `ToolRack`'s only job that survives).
- `Rescuer` autoload, hand slot, pickups, controls tutorial, review/hazard/kit
  panels, breaker/sign nodes, shock cue, arc fx, decision scripts: deleted.
- The LVR props in the .blend (breaker board, kit bench, hook, gloves, sign) are
  left in place as scenery. The .blend itself is untouched.
- Dev menu (F10) warps: primary survey, airway open, final compressions.
- Packaging names: `CPR Standalone` (export preset, SCORM manifest, zip name).

## Not verified (needs the editor)

Written without Blender, so the .blend room could not be imported and the scene
has not been run. Checked: every script compiles (only import-dependent files
could not be loaded headlessly), and no reference to a deleted symbol remains.
Please playtest:

- Casualty lands lying along X on the floor at `CprAnchor`, chest overlay with it.
- After Begin, the camera is on the head anchor with pills showing; `C` stands up.
- Radio on the bench still places the call; AED fetch still works.
- Run `tools/check_procedure_order.tscn`, `tools/check_run_order.tscn` and
  `scripts/cpr/cpr_headless_test.tscn`.

## Tuning points

- Player start is the authored one (`Player` in `main.tscn`); the camera moves to
  the casualty on Begin.
- `Casualty.align_yaw_deg` nudges the lay-out if it reads a few degrees off.
- Brief text: `scenario` / `assessment_note` exports on `cpr_brief.gd`.
