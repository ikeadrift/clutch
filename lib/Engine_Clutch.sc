// Four struck voices feeding a stereo room and limiter.
Engine_Clutch : CroneEngine {
    var group, bus, mix, voices;

    *new { arg context, doneCallback;
        ^super.new(context, doneCallback)
    }

    *wheelDef {
        ^SynthDef(\clutchWheel, { |out=0, hz=110, pan=0, t_hit=0, force=0.5,
            decay=0.34, metal=0.4, direction=1|
            var trig = T2A.ar(t_hit);
            var f = hz.clip(30,3100).lag(0.003);
            var duration = decay.clip(0.04,2);
            var env = Decay2.ar(trig,0.002,duration);
            var tick = Decay2.ar(trig,0.0006,0.03);
            var tone = SinOsc.ar(f * (1+(tick*0.36)));
            var partial = SinOsc.ar(f * (2.01+(metal*0.69))) * env.squared;
            var strike = BPF.ar(WhiteNoise.ar, (f*5+900+(direction*150)).clip(500,10500), 0.65);
            var sig = (tone*env) + (partial*(0.15+metal*0.46)) + (strike*tick*0.72);
            Out.ar(out,Pan2.ar((sig*force.lag(0.001)).tanh * 0.36,pan))
        })
    }

    *mixDef {
        ^SynthDef(\clutchMixer, { |in=0, out=0, level=0.7, space=0.22|
            var dry = In.ar(in,2);
            var room = FreeVerb2.ar(dry[0],dry[1],space.lag(0.08)*0.65,0.77,0.48);
            Out.ar(out,Limiter.ar(LeakDC.ar(room)*level.lag(0.025),0.87,0.006))
        })
    }

    alloc {
        Engine_Clutch.wheelDef.add;
        Engine_Clutch.mixDef.add;
        Crone.server.sync;

        bus = Bus.audio(Crone.server,2);
        group = Group.tail(context.xg);
        mix = Synth.tail(group,\clutchMixer,[\in,bus.index,\out,context.out_b]);
        voices = Array.fill(4,{ |i|
            Synth.before(mix,\clutchWheel,[\out,bus.index,\pan,(i-1.5)*0.31])
        });

        this.addCommand("clutchMix","ff",{ |m|
            mix.set(\level,m[1],\space,m[2]);
        });
        this.addCommand("strike","ifffff",{ |m|
            voices[m[1].asInteger-1].set(\hz,m[2],\force,m[3],\decay,m[4],
                \metal,m[5],\direction,m[6],\t_hit,1);
        });
    }

    free {
        group.freeAll;
        group.free;
        bus.free;
    }
}
