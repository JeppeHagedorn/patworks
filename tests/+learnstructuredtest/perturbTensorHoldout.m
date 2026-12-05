function changed=perturbTensorHoldout(data,rows)
    %perturbTensorHoldout - Change only complete held-out tensor samples
    changed=data; indices=repmat({':'},1,ndims(data.Tensor));
    indices{data.SampleMode}=rows;
    changed.Tensor(indices{:})=1.5*data.Tensor(indices{:})+.5;
    changed.y(rows,:)=changed.y(rows,:)+50;
    changed.Responses(rows,:)=changed.Responses(rows,:)+50;
end
