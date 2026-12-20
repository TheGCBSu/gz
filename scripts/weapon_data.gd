extends Resource
## Pure data for one gun. Filled from data/weapons.json by Config.make_weapon().

@export var id := ""
@export var display_name := "Pistol"
@export var sprite := ""              # file name inside res://sprites/
@export var damage := 12.0            # per projectile
@export var fire_rate := 3.0          # shots per second (the cap on attack speed)
@export var bullet_range := 420.0     # pixels
@export var bullet_speed := 720.0     # pixels per second
@export var projectile_count := 1     # projectiles per shot
@export var armor_pierce := 0.0       # share of armour each bullet ignores (armour penetration upgrade)
@export var fan_degrees := 0.0        # >0: extra projectiles fan out evenly to this half-angle, and the first always flies down the middle
@export var veer_chance := 0.5        # chance that a bullet strays from its aimed line (accuracy upgrades lower it)
@export var veer_degrees := 4.0        # how far a straying bullet ends up off its line at the end of its range (fixed per gun)
@export var magazine_size := 12
@export var reload_time := 1.3        # seconds
@export var color := Color(1.0, 0.9, 0.5)
@export var pierce_bodies := 1.0       # after the first zombie hit the bullet keeps flying this many zombie-body widths, hitting every zombie on the way
@export var knockback := 30.0          # how far (px) a hit shoves a zombie back
@export var bullet_radius := 4.0         # hitbox of each bullet in pixels (wider = easier to hit)
@export var laser_level := 1           # laser sight upgrade: aim guide is range x 0.2 x level
@export var laser_max_level := 5

var effect := ""                        # "" plain bullet, "explosive" (blast on first contact), "tesla" (arcs to nearby zombies)
var blast_radius := 70.0                # explosive: radius of the blast, px
var chain_range := 130.0                # tesla: how far an arc can jump, px
var fixed := false                      # true: no upgrades at all, every stat is as written in weapons.json
var upgrade_overrides := {}              # this gun's changes to the shared upgrade list (weapons.json)
var levels := {}                       # upgrade id -> level bought for this gun
var base := {}                         # the gun's stats before upgrades (filled by Config.make_weapon)
@export var headshot_bonus := 0.0       # flat extra headshot chance this gun adds to the player's
@export var sound := ""                # sounds/<name>.wav; empty = gun_<id>
@export var sound_db := 0.0            # volume offset
@export var pose := "handgun"          # name of a pose in data/poses.json
