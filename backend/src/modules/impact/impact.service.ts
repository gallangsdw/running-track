import { Injectable } from '@nestjs/common';
import { ImpactAnalysisPayload } from '../../database/schema';
import {
  ImpactEvaluationInput,
  evaluateImpactAnalysis,
} from './engine/impact-engine';

@Injectable()
export class ImpactService {
  evaluate(input: ImpactEvaluationInput): ImpactAnalysisPayload {
    return evaluateImpactAnalysis(input);
  }
}
