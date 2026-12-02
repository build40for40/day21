// The Day 23 daily guide: the page an NFC card opens (daily.html?list=<id>).
// One big button rings Mum through POST /calls with stage "daily". When she
// uses tick_item or end_call, the agent's day21.tool RPC lands here, goes to
// POST /calls/tool (which ticks the card on Day 23), and her tool result is
// whatever the Worker says she should hear.
(function(){
  var API="/day21/api/v1";
  var LIVEKIT="https://cdn.jsdelivr.net/npm/livekit-client@2.24.1/dist/livekit-client.umd.js";
  var LIVEKIT_SRI="sha384-GpoGEkJlx2sLomFuCCD/fOOaQojhrcwfW03ncXAYsWGWrC3G72awbt2c21WDrOvH";
  var TOOL_RPC="day21.tool",TOOL_INVALID=2422,TOOL_FAILED=2500;
  var AGENT_WAIT_MS=20000,CALL_MS=10*60*1000;

  var $=function(sel){return document.querySelector(sel)};
  var els={label:$("[data-label]"),say:$("[data-say]"),heard:$("[data-heard]"),ticks:$("[data-ticks]"),talk:$("[data-talk]"),end:$("[data-end]"),form:$("[data-form]"),text:$("[data-text]")};
  var list=new URLSearchParams(location.search).get("list")||"";

  function installId(){
    var id;
    try{id=localStorage.getItem("day21.install")}catch(e){}
    if(id&&/^[A-Za-z0-9-]{16,64}$/.test(id))return id;
    id=crypto.randomUUID();
    try{localStorage.setItem("day21.install",id)}catch(e){}
    return id;
  }

  var loading;
  function loadLiveKit(){
    if(window.LivekitClient)return Promise.resolve(window.LivekitClient);
    return loading=loading||new Promise(function(ok,fail){
      var s=document.createElement("script");
      s.src=LIVEKIT;s.integrity=LIVEKIT_SRI;s.crossOrigin="anonymous";s.async=true;
      s.onload=function(){window.LivekitClient?ok(window.LivekitClient):fail(new Error("livekit"))};
      s.onerror=function(){loading=null;fail(new Error("livekit"))};
      document.head.appendChild(s);
    });
  }

  function post(path,body){
    return fetch(API+path,{method:"POST",headers:{"Content-Type":"application/json","X-Install-Id":installId()},body:JSON.stringify(body)})
      .then(function(res){return res.json().catch(function(){return{}}).then(function(out){out.status=res.status;out.ok=res.ok;return out})});
  }

  function shown(text){return text.replace(/\[\[[a-z]+\]\]/g," ").replace(/\s{2,}/g," ").trim()}
  function say(text){els.say.textContent=text}

  var LK,room,mic,agentState="",ending=false,endTimer,capTimer,agentWait,mumSegment=null,mumText="";

  function idle(message){
    ending=false;
    clearTimeout(endTimer);clearTimeout(capTimer);clearTimeout(agentWait);
    var r=room;room=null;
    if(r)r.disconnect().catch(function(){});
    if(mic){mic.stop();mic=null}
    document.querySelectorAll("audio").forEach(function(a){a.remove()});
    if(message)say(message);
    els.heard.textContent="";
    els.talk.disabled=false;
    els.talk.className="talk";
    els.talk.textContent="Tap to talk";
    els.end.hidden=true;els.form.hidden=true;
  }

  function live(){
    els.talk.disabled=true;
    els.talk.className="talk live"+(agentState==="speaking"?" speaking":"");
    els.talk.textContent=agentState==="speaking"?"Speaking…":agentState==="thinking"?"Thinking…":"Listening…";
    els.end.hidden=false;els.form.hidden=false;
  }

  function onTranscript(reader,from){
    var info=reader.info||{},attrs=info.attributes||{};
    var mine=from&&room&&room.localParticipant&&from.identity===room.localParticipant.identity;
    var segment=attrs["lk.segment_id"]||info.id;
    var first=true;
    (async function(){
      try{
        for await(var chunk of reader){
          if(mine){els.heard.textContent=shown(chunk)?"You: "+shown(chunk):""}
          else{
            mumSegment=segment;
            mumText=first?chunk:mumText+chunk;
            if(shown(mumText))say(shown(mumText));
          }
          first=false;
        }
      }catch(e){}
    })();
  }

  function agentIn(){
    if(!room)return null;
    var found=null;
    room.remoteParticipants.forEach(function(p){if(p.isAgent||(LK.ParticipantKind&&p.kind===LK.ParticipantKind.AGENT))found=p});
    return found;
  }

  function watchAgent(){
    var agent=agentIn();
    if(!agent)return;
    clearTimeout(agentWait);
    var state=(agent.attributes||{})["lk.agent.state"]||"";
    var was=agentState;
    agentState=state;
    if(room)live();
    // After end_call, hang up once she's finished saying goodbye.
    if(ending&&was==="speaking"&&state!=="speaking")idle();
  }

  function ticked(item){
    if(!item)return;
    var li=document.createElement("li");
    li.textContent=item.title;
    els.ticks.appendChild(li);
  }

  function onTool(data){
    var call;
    try{call=JSON.parse(data.payload)}catch(e){return Promise.reject(new LK.RpcError(TOOL_FAILED,"The page couldn’t read that."))}
    return post("/calls/tool",{stage:"daily",list:list,name:call.name,input:call.input,now:new Date().toISOString()}).then(function(out){
      if(!out.ok)throw new LK.RpcError(out.error==="tool_invalid"?TOOL_INVALID:TOOL_FAILED,out.message||"The list couldn’t take that.");
      var event=out.event||{};
      if(event.type==="tick"){ticked(event.ticked);return event.say}
      if(event.type==="tick_refused")return event.say;
      if(event.type==="daily_end"){
        ending=true;
        endTimer=setTimeout(function(){idle()},agentState==="speaking"?15000:6000);
        return"ok";
      }
      return"ok";
    },function(e){
      if(e instanceof LK.RpcError)throw e;
      throw new LK.RpcError(TOOL_FAILED,"The list couldn’t be reached. Tell them it didn’t save, and ask them to tap the card instead.");
    });
  }

  async function start(){
    if(!list){say("This card isn’t set up yet. Ask your family to check the link.");return}
    els.talk.disabled=true;els.talk.textContent="Calling…";
    say("Just a moment.");
    try{LK=await loadLiveKit()}catch(e){return idle("Couldn’t connect. Check the internet and try again.")}
    room=new LK.Room({adaptiveStream:false,dynacast:false});
    room.startAudio().catch(function(){});
    try{mic=await LK.createLocalAudioTrack({echoCancellation:true,noiseSuppression:true,autoGainControl:true})}catch(e){mic=null}

    var ticket;
    try{ticket=await post("/calls",{stage:"daily",list:list,now:new Date().toISOString()})}
    catch(e){return idle("Couldn’t connect. Try again in a minute.")}
    if(!room)return;
    if(ticket.status===404)return idle("I can’t find today’s list. Ask your family to check the card.");
    if(!ticket.ok)return idle("I can’t talk just now. You can still tap your cards.");

    var R=LK.RoomEvent;
    room.registerRpcMethod(TOOL_RPC,onTool);
    room.registerTextStreamHandler("lk.transcription",onTranscript);
    room.on(R.TrackSubscribed,function(track){
      if(track.kind!=="audio")return;
      var el=track.attach();el.hidden=true;document.body.appendChild(el);
    });
    room.on(R.ParticipantConnected,watchAgent);
    room.on(R.ParticipantAttributesChanged,watchAgent);
    room.on(R.ParticipantDisconnected,function(p){if(p.isAgent||p.kind===LK.ParticipantKind.AGENT)idle()});
    room.on(R.Disconnected,function(){if(room)idle()});

    try{await room.connect(ticket.server_url,ticket.participant_token)}
    catch(e){return idle("Couldn’t connect. Try again in a minute.")}
    if(!room)return;
    if(mic)await room.localParticipant.publishTrack(mic).catch(function(){mic.stop();mic=null});
    if(ticket.next)els.label.textContent="Next: "+ticket.next.title;
    live();
    agentWait=setTimeout(function(){if(!agentIn())idle("No answer just now. Try again in a minute.")},AGENT_WAIT_MS);
    capTimer=setTimeout(function(){idle()},CALL_MS);
    watchAgent();
  }

  els.talk.onclick=function(){if(!room)start()};
  els.end.onclick=function(){idle("Bye for now. Tap a card whenever you need me.")};
  els.form.onsubmit=function(e){
    e.preventDefault();
    var text=els.text.value.trim();
    if(!text||!room)return;
    els.text.value="";
    els.heard.textContent="You: "+text;
    room.localParticipant.sendText(text,{topic:"lk.chat"}).catch(function(){});
  };
  if(!list)say("This card isn’t set up yet. Ask your family to check the link.");
})();
