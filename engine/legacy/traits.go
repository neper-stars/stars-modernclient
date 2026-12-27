package legacy

// primaryTraits are what the game writes about each of them, in the order of its numbers.
var primaryTraits = []string{
	"You must expand to survive. You are given a small and cheap colony hull and an engine which travels at Warp 6 using no fuel. Your race will grow at twice the growth rate you select in step four; however, the maximum population for a given planet is cut in half. The completely flexible Meta Morph hull will be available only to your race.",
	"You can sneak through enemy territory and execute stunning surprise attacks. You are given top-drawer cloaks and all your ships have 75% cloaking built in. Cargo does not decrease your cloaking abilities. The Stealth Bomber and Rogue are at your disposal, as are a scanner, shield and armor with stealthy properties. Two scanners which allow you to steal minerals from enemy fleets and planets are also available. You may safely travel through mine fields at one warp speed faster than the limits.",
	"You rule the battle field. Your colonists attack better, your ships are faster in battle, and you build weapons 25% cheaper than other races.You start the game with a knowledge of Tech 6 weapons and Tech 1 in energy and propulsion. Unfortunately, your race doesn't understand the necessity of building any but the most basic planetary defenses and no mine fields.",
	"You are an expert at fiddling with planetary environments. You start the game with Tech 6 in Biotechnology and a ship capable of terraforming planets from orbit. You can arm your ships with bombs that unterraform enemy worlds. Terraforming costs you nothing and planets you leave revert to their original environments. Planets you own have up to a 10% chance of permanently improving an environment variable by 1% per year.",
	"You are strong and hard to defeat. Your colonists repel attacks better, your ships heal faster, you have special battle devices that protect your ships and can lay Speed Trap mine fields. You have a device that acts as both a shield and armor. Your peace-loving people refuse to build Smart Bombs. Planetary defenses cost you 40% less, though weapons cost you 25% more. Your colonists are able to reproduce while being transported by your fleets.",
	"You are an expert in laying mine fields. You have a vast array of mine types at your disposal and two unique hull design which are made for mine dispersal. Your mine fields act as scanners and you have the ability to remote detonate your own Standard mine fields. You may safely travel two warp speeds faster than the stated limits through enemy mine fields. You start the game with 2 mine laying ships and Tech 2 in Propulsion and BioTech.",
	"Your race excels at accelerating mineral packets to distant planets. You start with a Warp 5 accelerator at your home starbase and Tech 4 Energy. You will eventually be able to fling packets at the mind numbing speed of Warp 13. You can fling smaller packets and all of your packets have penetrating scanners embedded in them. You will start the game owning a second planet some distance away if the universe size isn't tiny. Packets you fling that aren't fully caught have a chance of terraforming the target planet.",
	"Your race excels in building stargates. You start with Tech 5 in Propulsion and Construction. You start the game with a second planet if the universe size isn't tiny. Both planets have stargates. Eventually you may build stargates which have unlimited capabilities. Stargates cost you 25% less to build. Your race can automatically scan any enemy planet with a stargate which is in range of one of your stargates. Exceeding the safety limits of stargates is less likely to kill your ships.",
	"Your race developed in an alternate plane. Your people cannot survive on planets and live in orbit on your starbases, which are 20% cheaper to build. You cannot build planetary installations, but your people have an intrinsic ability to mine and scan for enemy fleets. You can remote mine your own worlds. If a starbase is destroyed, all your colonists orbiting that world are killed. Your population maximums are determined by the type of starbase you have. You will eventually be able to build the Death Star.",
	"Your race does not specialize in a single area. You start the game with Tech 3 in all areas and an assortment of ships. Your Scout, Destroyer, and Frigate hulls have a built-in penetrating scanner which grows more powerful as your Electronics tech increases. Your maximum planetary population is 20% greater than other races.",
}

// lesserTraits are in the order of their bits.
var lesserTraits = []string{
	"This gives you the Fuel Mizer and Galaxy Scoop engines and increases your starting Propulsion tech by 1 level. All engines use 15% less fuel.",
	"Allows you to terraform by investing solely in Biotechnology. You may terraform a variable up to 30%. Terraforming costs 30% less.",
	"Gives you three additional mining hulls and two new robots. You will start the game with two Midget-Miners. Don't pick 'Only Basic Remote Mining' with this option.",
	"Gives you two new starbase designs. The Stardock allows you to build light ships. The Ultra Station is a formidable weapons platform. Your starbases cost 20% less and are 20% cloaked.",
	"Your race takes a holistic approach to research. Only half of the resources dedicated to research will be applied to the current field of research; however, 15% of the total will be applied to all other fields.",
	"When you scrap a fleet at a starbase, you recover 90% of the minerals and some of the resources. The resources are available for use the next year. Scrapping at a planet gives you half the starbase amount.",
	"Allows you to turn resources into minerals four times more efficiently than other races. This may be performed at any planet you own.",
	"No engines which travel at Warp 5 or greater burning no fuel will be available. However, the Interspace-10 engine will be available. This drive travels at Warp 10 without taking damage.",
	"You can throw engines together at half cost; however, at speeds in excess of Warp 6, there is a 10% chance the engines won't engage. You start with Propulsion one level higher than you would otherwise.",
	"The only mining ship available to you will be the Mini-Miner. This trait overrides 'Advanced Remote Mining'. Your maximum population per planet is increased by 10%.",
	"No planet penetrating scanners will be available to you. However, conventional scanners will have their range doubled.",
	"You will start with 30% fewer colonists.",
	"New techs initially cost twice as much to build. As soon as you exceed all of the tech requirements by one level, the cost drops back to normal. Miniaturization occurs at 5% a level and pegs at 80%.",
	"All shields are 40% stronger than the listed rating. Shields regenerate 10% of maximum strength after every round of battle. However, your armor will only be 50% of its rated strength.",
}

// leftovers are what the points that the player did not use can buy.
var leftovers = []string{
	"Surface minerals",
	"Mineral concentrations",
	"Mines",
	"Factories",
	"Defenses",
}
