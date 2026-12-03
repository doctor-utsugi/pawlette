class_name PoseItem
extends Stroke

## A 3D mannequin's pose, the one item on a pose layer: each joint's turn
## (Quaternion, relative to its parent), where the figure stands and where
## the camera looks from. Immutable like every item: a change is a new
## PoseItem, so undo and saving need nothing of their own.

var pose := {}


static func make(values := {}) -> PoseItem:
	var p := PoseItem.new()
	# A pose kept before PoseForge's figures came (no "model") stays the
	# jointed mannequin it was posed on.
	p.pose = PoseView.default_pose(not values.is_empty() and not values.has("model"))
	p.pose.merge(values, true)
	return p
