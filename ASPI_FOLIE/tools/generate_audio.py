#!/usr/bin/env python3
"""Original synthesized game audio. No samples or third-party audio assets."""
from pathlib import Path
import json
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "audio"
RATE = 44100
rng = np.random.default_rng(8719)

def write(name, data, loop=False):
    data = np.asarray(data, dtype=float)
    # Explicit headroom; no clipping, smooth endpoint fades for one-shot effects.
    maximum = max(.01, float(np.max(np.abs(data))))
    data = data / maximum * .52
    n = min(len(data)//4, int(RATE*.012))
    data[:n] *= np.linspace(0, 1, n)
    data[-n:] *= np.linspace(1, 0, n)
    with wave.open(str(OUT / (name + '.wav')), 'wb') as output:
        output.setnchannels(1); output.setsampwidth(2); output.setframerate(RATE)
        output.writeframes((data * 32767).astype('<i2').tobytes())
    return {'file':name+'.wav','duration':round(len(data)/RATE,3),'sampleRate':RATE,'channels':1,'loop':loop,'source':'Original mathematical synthesis; no external samples'}

def pluck(freq, duration, decay=5):
    t = np.arange(int(RATE*duration))/RATE
    return (np.sin(2*np.pi*freq*t)+.27*np.sin(2*np.pi*freq*2*t)+.1*np.sin(2*np.pi*freq*3*t))*np.exp(-decay*t)

def melody(notes, gap, duration):
    signal = np.zeros(int(RATE*duration))
    for index, freq in enumerate(notes):
        sound = pluck(freq, min(.8,duration-index*gap), 7)
        start = int(index*gap*RATE); end = min(start+len(sound),len(signal))
        signal[start:end] += sound[:end-start]
    return signal

def main():
    OUT.mkdir(exist_ok=True); records=[]
    t=np.arange(int(RATE*.25))/RATE
    records.append(write('Capture', np.sin(2*np.pi*(550*t+850*t*t))*np.exp(-19*t)))
    records.append(write('Sell', melody([659.25,830.61,987.77,1318.51], .085,.7)))
    records.append(write('Upgrade',melody([392,493.88,587.33,783.99,987.77], .13,1.1)))
    records.append(write('Pack',melody([523.25,659.25,783.99,1046.5,1318.5,1567.98],.105,1.25)))
    # Obtain: a rising sparkle chord for the pack reveal pop-up.
    t=np.arange(int(RATE*1.4))/RATE
    obtain=melody([783.99,987.77,1174.66,1567.98,1975.53],.07,1.4)+.25*np.sin(2*np.pi*(1200*t+1400*t*t))*np.exp(-6*t)
    records.append(write('Obtain',obtain))
    t=np.arange(int(RATE*.5))/RATE
    noise=rng.normal(0,1,len(t)); noise=np.convolve(noise,np.ones(15)/15,mode='same')
    records.append(write('Blow',noise*np.sin(np.pi*t/.5)**2+0.2*np.sin(2*np.pi*120*t)*np.exp(-9*t)))
    t=np.arange(RATE*2)/RATE
    records.append(write('Suction',(.7*np.sin(2*np.pi*96*t)+.25*np.sin(2*np.pi*192*t)+.05*rng.normal(size=len(t)))*(.85+.15*np.sin(2*np.pi*4*t)),True))
    # 16-second, harmonically simple, lightly swung original shop-floor loop.
    signal=np.zeros(RATE*16); chords=[(261.63,329.63,392),(220,261.63,329.63),(174.61,220,261.63),(196,246.94,293.66)]
    for bar, chord in enumerate(chords):
        for step in range(8):
            start=int((bar*4+step*.5)*RATE)
            note=pluck(chord[step%3]*(2 if step%4==3 else 1), .85,5)*.32
            end=min(len(signal),start+len(note));signal[start:end]+=note[:end-start]
        for beat in range(4):
            start=int((bar*4+beat)*RATE); note=pluck(chord[0]/2,.6,7)*.16
            signal[start:start+len(note)]+=note
    records.append(write('Ambient',signal,True))
    (OUT/'manifest.json').write_text(json.dumps({'authoring':'ASPI FOLIE original synthesis','assets':records},ensure_ascii=False,indent=2)+'\n')
    print(f'{len(records)} original PCM WAV files created')
if __name__=='__main__':main()
