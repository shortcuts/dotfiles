// Shelf cup for the WUBEN X3 charging stand on an IKEA Skadis board.
//
// INTENT
//   The cup grips only the stand's lower 10 mm. The light still drops onto the stand
//   from above. The stand's USB-C side faces the room, through the V-notch in the front wall.
//
// ORIGIN OF THE DIMENSIONS
//   Pocket, walls and notch: measured on the Multiboard dock, Printables 1389267,
//   file wuben_x3_multiboard_no_hole.stl. Its Multiboard peg is replaced by Skadis hooks.
//   Skadis slots: 5 x 15 mm, 40 mm pitch in one row, board 5 mm. Standard values, not
//   measured on the user's board.
//
// HOOKS
//   Same L hook as xteink-skadis-dock: push the stem through the slot, drop 9 mm, and the
//   stem rests on the slot's lower edge. Lift 9 mm (`foot_drop`) to unhook.
//   The hooks sit at the top of a tall back plate. The stand's weight tips the cup forward,
//   so the plate's bottom edge presses on the board, and a taller plate lowers the hook load.
//
// PRINTING
//   The STL lies on its left side wall. Each hook is then a flat L in the layer plane, so
//   bending loads it along the layers, not across them.
//   The lower hook starts 2.95 mm above the bed: use support from the build plate only.
//   The right side wall bridges 10 mm over the pocket.
//
// NOT VERIFIED (no test print yet)
//   - The pocket has no added clearance, same as the source model.
//   - Hook clearance `play` on the user's board.

pocket_w = 46.5;       // Pocket width, along the board (mm)
pocket_d = 28.1;       // Pocket depth, away from the board (mm)
pocket_ch = 3.1757;    // Pocket corner chamfer (mm)
fit = 0;               // [0:0.1:1] Extra clearance on each pocket side (mm)
wall = 2;              // Side and front wall (mm)
floor_t = 2;           // Floor (mm)
wall_h = 10;           // Wall height above the floor: how much of the stand the cup grips (mm)
notch_bot = 17.4;      // Front notch width at the floor (mm)
notch_top = 37.4;      // Front notch width at the rim (mm)

plate_t = 3;           // Back plate thickness, thicker than the source wall because it carries the load (mm)
plate_h = 30;          // Back plate height from the floor's underside (mm)

slot_w = 5;            // Skadis slot width (mm)
slot_h = 15;           // Skadis slot height (mm)
slot_pitch = 40;       // Slots in one row repeat every 40 mm
board_t = 5;           // Skadis board thickness (mm)
play = 0.4;            // Clearance so the hook slides in (mm)
stem_h = 5;            // Stem height, rests on the slot's lower edge (mm)
foot_t = 2.4;          // Foot thickness behind the board (mm)
foot_drop = 9;         // Foot length below the stem; lift this far to unhook (mm)
stem_top = plate_h - 6;  // Stem top, below the plate's corner chamfers so the whole stem face meets the plate (mm)

// Use frame: x along the board, y away from the board (board front at y = 0), z up.
outer_w = pocket_w + 2 * (fit + wall);
cx = outer_w / 2;
cup_y0 = plate_t;                           // pocket back
cup_y1 = plate_t + pocket_d + 2 * fit;      // pocket front
hook_w = slot_w - 0.4;
assert(stem_h + foot_drop < slot_h, "hook taller than slot");
assert(stem_top - stem_h - foot_drop >= 0, "foot reaches below the plate");

module pocket2d(d = 0) {
    w = pocket_w + 2 * fit;
    dp = pocket_d + 2 * fit;
    c = pocket_ch;
    offset(delta = d) polygon([[c, 0], [w - c, 0], [w, c], [w, dp - c], [w - c, dp], [c, dp], [0, dp - c], [0, c]]);
}

module cup() {
    difference() {
        union() {
            // walls and floor; the back edge is cut flat to meet the plate
            intersection() {
                translate([wall + fit, cup_y0, 0]) linear_extrude(floor_t + wall_h) pocket2d(wall);
                translate([0, cup_y0, 0]) cube([outer_w, pocket_d + 2 * fit + wall, floor_t + wall_h]);
            }
            // back plate, top corners chamfered like the cup
            translate([0, plate_t, 0]) rotate([90, 0, 0]) linear_extrude(plate_t)
                polygon([[0, 0], [outer_w, 0], [outer_w, plate_h - 4.35], [outer_w - 4.35, plate_h],
                         [4.35, plate_h], [0, plate_h - 4.35]]);
        }
        translate([wall + fit, cup_y0, floor_t]) linear_extrude(wall_h + 1) pocket2d();
        // front V-notch: the USB-C port faces the room through it
        translate([cx, cup_y1 + wall + 1, 0]) rotate([90, 0, 0])
            linear_extrude(wall + 3) polygon([[-notch_bot / 2, floor_t], [notch_bot / 2, floor_t],
                [notch_top / 2 + 1, floor_t + wall_h + 1], [-notch_top / 2 - 1, floor_t + wall_h + 1]]);
    }
}

module hook() {
    stem_len = board_t + play;
    translate([-hook_w / 2, 0, 0]) {
        // stem through the slot
        translate([0, -stem_len - 0.01, stem_top - stem_h]) cube([hook_w, stem_len + 0.02, stem_h]);
        // foot behind the board, hangs below the stem
        translate([0, -stem_len - foot_t, stem_top - stem_h - foot_drop]) cube([hook_w, foot_t, stem_h + foot_drop]);
    }
}

// Print on the left side wall: x becomes z.
rotate([0, -90, 0]) {
    cup();
    for (s = [-1, 1]) translate([cx + s * slot_pitch / 2, 0, 0]) hook();
}
