import React from 'react';
import dsplayIconUrl from '../assets/dsplay-icon.png';

interface BrandLogoProps {
  size?: number;
  alt?: string;
}

export const BrandLogo: React.FC<BrandLogoProps> = ({ size = 32, alt = 'DSplay' }) => {
  const radius = size >= 40 ? 12 : 10;
  return (
    <span
      className="brand-mark brand-mark-logo"
      style={{ width: size, height: size, borderRadius: radius }}
    >
      <img src={dsplayIconUrl} alt={alt} width={size} height={size} draggable={false} />
    </span>
  );
};
