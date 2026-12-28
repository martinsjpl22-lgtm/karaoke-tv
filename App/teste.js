(function(){var p,e=[],s;document.body.innerHTML='<div id=kp></div>';
window.onYouTubeIframeAPIReady=function(){p=new YT.Player('kp',{width:960,height:540,videoId:'VIDEO',playerVars:{controls:0,playsinline:1,autoplay:1,origin:location.origin},events:{onReady:function(){p.playVideo()},onStateChange:function(x){s=x.data},onError:function(x){e.push(x.data)},onAutoplayBlocked:function(){e.push('bloqueado')}}})};
window.st=function(){return JSON.stringify({t:p&&p.getCurrentTime?p.getCurrentTime():-1,dur:p&&p.getDuration?p.getDuration():-1,estado:s,erros:e,mudo:p&&p.isMuted?p.isMuted():null,q:p&&p.getPlaybackQuality?p.getPlaybackQuality():''})};
var c=document.createElement('script');c.src='https://www.youtube.com/iframe_api';document.head.appendChild(c)})();0
