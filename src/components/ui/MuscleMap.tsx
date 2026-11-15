'use client';

import React from 'react';
import Model, { IExerciseData, Muscle } from 'react-body-highlighter';

type MuscleGroup = 'CHEST' | 'BACK' | 'SHOULDERS' | 'ARMS' | 'CORE' | 'LEGS' | 'FULL_BODY' | 'CARDIO_GROUP';

interface MuscleMapProps {
  activeMuscles: MuscleGroup[];
  height?: number;
  activeColor?: string;
  className?: string;
}

export default function MuscleMap({
  activeMuscles,
  height = 300,
  activeColor = '#00e5ff',
  className = ''
}: MuscleMapProps) {

  // Map our high-level MuscleGroups to react-body-highlighter specific muscles
  const mapMuscleGroupToSpecific = (group: MuscleGroup): Muscle[] => {
    switch (group) {
      case 'CHEST': return ['chest'];
      case 'BACK': return ['upper-back', 'lower-back', 'trapezius'];
      case 'SHOULDERS': return ['front-deltoids', 'back-deltoids'];
      case 'ARMS': return ['biceps', 'triceps', 'forearm'];
      case 'CORE': return ['abs', 'obliques'];
      case 'LEGS': return ['quadriceps', 'hamstring', 'calves', 'gluteal', 'adductor', 'abductors'];
      case 'FULL_BODY': 
      case 'CARDIO_GROUP':
        return [
          'chest', 'upper-back', 'lower-back', 'trapezius', 
          'front-deltoids', 'back-deltoids', 'biceps', 'triceps', 
          'forearm', 'abs', 'obliques', 'quadriceps', 'hamstring', 
          'calves', 'gluteal'
        ];
      default: return [];
    }
  };

  const getActiveSpecificMuscles = (): Muscle[] => {
    const specific: Set<Muscle> = new Set();
    activeMuscles.forEach(group => {
      const mapped = mapMuscleGroupToSpecific(group);
      mapped.forEach(m => specific.add(m));
    });
    return Array.from(specific);
  };

  const activeSpecificMuscles = getActiveSpecificMuscles();

  const data: IExerciseData[] = [
    {
      name: 'Workout',
      muscles: activeSpecificMuscles
    }
  ];

  return (
    <div 
      className={className} 
      style={{ 
        display: 'flex', 
        justifyContent: 'space-around', 
        alignItems: 'center',
        width: '100%',
        height: `${height}px`,
        position: 'relative'
      }}
    >
      <div style={{ width: '45%', height: '100%', display: 'flex', justifyContent: 'center' }}>
        <Model 
          type="anterior" 
          data={data} 
          highlightedColors={[activeColor]}
          bodyColor="#1a1f26"
          style={{ height: '100%', width: 'auto' }}
        />
      </div>
      <div style={{ width: '45%', height: '100%', display: 'flex', justifyContent: 'center' }}>
        <Model 
          type="posterior" 
          data={data} 
          highlightedColors={[activeColor]}
          bodyColor="#1a1f26"
          style={{ height: '100%', width: 'auto' }}
        />
      </div>
    </div>
  );
}
