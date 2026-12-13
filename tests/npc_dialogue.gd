extends SceneTree
const Runtime=preload("res://playback/event_player.gd")
const HEAD:="none/8 6/Ryoji 3 7 1 farmer 12 7 3/"
var r=Runtime.new()
var checks:=0
var failures:=0
var replies:={"yes":"太好啦！$h","no":"这样啊。$s","old":"$p a#上回答应了|上回拒绝了","loop":"$q 1 old#再问？#$r a 10 yes#行"}
var ask:='$q a/b old#一起走？#$r a 20 yes#好#$r b -10 no#不了'

func check(ok: bool,title: String):
	checks+=1
	if not ok:
		printerr("FAIL ",title)
		failures+=1

func play(body: String,target:=3):
	r.start(HEAD+body+"/end","Demo",{},target)
	r.advance(0.5)

func _initialize():
	r.npc.lookup=func(_id,key):return replies.get(key,"")
	for a in 2:
		play('speak Ryoji "'+ask+'"/speak Ryoji "'+ask+'"/pause 200')
		check(r.wait_kind==Runtime.WAITING_CHOICE and r.speech.choices==["好","不了"],"ask")
		r.advance(20)
		check(r.current==3 and not r.paused,"no automatic answer")
		r.answer(a)
		check(r.speech.pages[0].expression==a+1 and r.npc.friendship.Ryoji==[20,-10][a],"reply")
		r.advance(1.7)
		check(r.current==4 and r.speech.pages[0].text==["上回答应了","上回拒绝了"][a],"seen and prerequisite")
		r.advance(10)
		check(r.terminal,"end")
	r.speech.auto=false
	play("speak Ryoji \"开场白#$y '去哪里？_山上_好啊*出发！$h_家里_好吧。'#$b#再见。\"/pause 500")
	check(r.speech.pages[0].text=="开场白" and not r.speech.choices,"prefix")
	r.confirm()
	r.confirm()
	check(r.speech.choices==["山上","家里"],"quick question")
	r.paused=true
	r.answer(0)
	check(r.wait_kind==Runtime.WAITING_CHOICE,"pause")
	r.paused=false
	r.answer(0)
	check(r.speech.pages.size()==2 and r.speech.pages[1].expression==1 and not r.npc.seen,"quick inline")
	for i in 4: r.confirm()
	check(r.speech.pages[0].text=="再见。","suffix")
	r.speech.auto=true
	play('question null "#A#B"/speak Ryoji "'+ask+'"/splitSpeak Ryoji "A~B"')
	r.answer(1)
	r.advance(0.5)
	r.answer(0)
	r.advance(1.7)
	check(r.speech.pages[0].text=="B","event answer remains separate")
	play('speak Ryoji "$p a b#是|否"')
	check(r.speech.pages[0].text=="否","reset between plays")
	r.conditions={"b":true}
	play('speak Ryoji "$p a b#是|否"')
	check(r.speech.pages[0].text=="是","simulated")
	r.conditions.clear()
	play('speak Ryoji "$q -1 null#继续？#$r x 0 loop#继续"')
	r.answer(0)
	check(r.speech.choices==["行"],"nested reply")
	r.answer(0)
	check(r.speech.pages[0].text=="太好啦！","nested result")
	play('speak Ryoji "$q -1 null#测试#$r 1 0 missing#确定"/pause 200')
	r.answer(0)
	check(r.current==4 and r.logged.size()>0,"missing key")
	play('speak Ryoji "$q -1 null#测试#$r broken#确定"')
	check(r.paused and r.error!="","invalid")
	r.stop()
	check(not r.npc.seen and not r.npc.friendship and not r.speech.open,"cleanup")
	print("NPC checks=",checks," failures=",failures)
	quit(failures)
