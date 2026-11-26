extends TestSuite
## Burning score (D-P02): the Power / Count boxes catch fire when the group being picked or scored
## would finish the hunter, like Balatro's score when the hand beats the blind.

const COVERS: Array[String] = ["ui/components/score_panel.gd"]


func test_group_that_reaches_the_hp_burns() -> void:
	_check(ScorePanel.burning(0.0, 20.0, 5.0, 0.0, -1.0, 100.0), "100 strength against 100 HP burns")
	_check(not ScorePanel.burning(0.0, 20.0, 4.0, 0.0, -1.0, 100.0), "80 strength against 100 HP does not")


func test_army_before_the_group_counts() -> void:
	_check(ScorePanel.burning(60.0, 10.0, 4.0, 60.0, -1.0, 100.0), "60 army + 40 strength reaches 100 HP")


func test_projected_damage_counts() -> void:
	_check(ScorePanel.burning(0.0, 10.0, 2.0, 0.0, 150.0, 100.0), "trinket-boosted projection reaches the HP")


func test_empty_group_never_burns() -> void:
	_check(not ScorePanel.burning(500.0, 0.0, 0.0, 500.0, 500.0, 100.0), "no group in the boxes, no fire")
	_check(not ScorePanel.burning(0.0, 10.0, 10.0, 0.0, -1.0, 0.0), "no hunter HP, no fire")
