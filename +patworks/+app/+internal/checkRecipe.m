function checkRecipe(recipe, refit)
    %checkRecipe - One check of the Recipe= of every app window
    %   patworks.app.internal.checkRecipe(RECIPE) errors unless RECIPE is
    %   empty or one unfitted patworks.Pipeline of preprocessing steps:
    %       patworks:app:RecipeType     - not a scalar Pipeline
    %       patworks:app:RecipeHasModel - a step (any step) is a model (it
    %                                     has a predict method)
    %       patworks:app:FittedRecipe   - the Pipeline or a step is fitted
    %   checkRecipe(RECIPE, REFIT) words the fitted message with REFIT,
    %   how the window fits it (default "the window refits it in every
    %   fold").
    %
    %   See also patworks.Pipeline

    arguments
        recipe
        refit (1,1) string = "the window refits it in every fold"
    end
    if isempty(recipe)
        return
    end
    if ~(isa(recipe, 'patworks.Pipeline') && isscalar(recipe))
        error('patworks:app:RecipeType', 'Recipe must be an unfitted patworks.Pipeline of preprocessing steps.');
    end
    fitted = recipe.IsFitted;
    for k = 1:numel(recipe.Steps)
        step = recipe.Steps{k};
        if ismethod(step, 'predict')
            error('patworks:app:RecipeHasModel', ...
                'Step %d of the recipe is a model (%s): pass the preprocessing steps only.', k, class(step));
        end
        fitted = fitted || (isprop(step, 'IsFitted') && step.IsFitted);
    end
    if fitted
        error('patworks:app:FittedRecipe', 'The recipe is fitted. Pass the unfitted Pipeline: %s.', refit);
    end
end
