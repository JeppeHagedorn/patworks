function [values, leaves] = predictTree(tree, X)
    %predictTree - Drop rows of X down a fitted CART tree
    %   [V,LEAF] = predictTree(TREE,X) returns the leaf values (m-by-1 for
    %   regression, m-by-K class proportions) and the leaf node of every row
    %   of the raw predictor matrix X (a row goes left when
    %   X(:,Variable) <= Threshold). All rows advance one level per pass, so
    %   the cost is O(m*depth) vectorised operations.
    %
    %   See also patworks.internal.trees.growTree
    m = size(X, 1);
    node = ones(m, 1);
    active = find(tree.Variable(node) > 0);
    while ~isempty(active)
        current = node(active);
        x = X(sub2ind(size(X), active, tree.Variable(current)));
        goLeft = x <= tree.Threshold(current);
        nextNode = tree.Right(current);
        nextNode(goLeft) = tree.Left(current(goLeft));
        node(active) = nextNode;
        active = active(tree.Variable(nextNode) > 0);
    end
    values = tree.Value(node, :);
    leaves = node;
end
