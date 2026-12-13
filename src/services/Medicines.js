import { supabase } from '../supabase/supabase.js'

export async function addCategory(categoryData) {
    try {
        const { data, error } = await supabase
            .from('medicine_categories')
            .insert([
                {
                    category_name: categoryData.name,
                    description: categoryData.description,
                    status: 'Active'
                }
            ])
            .select()

        if (error) throw error
        return { data, error: null }
    } catch (error) {
        console.error('Error in addCategory service:', error.message)
        return { data: null, error }
    }
}

export async function updateCategoryStatus(categoryId, status) {
    const { data, error } = await supabase
        .from('medicine_categories')
        .update({ status })
        .eq('category_id', categoryId)
        .select()
        .single()

    if (error) throw new Error(error.message)

    return data
}

export async function AddMedicine(MedicineData, imageFile = null) {
    let uploadedPath = null;

    try {
        let imageUrl = null;

        if (imageFile) {
            const ext = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' }[imageFile.type];
            if (!ext) throw new Error('Choose a JPG, PNG, or WebP image.');
            if (imageFile.size > 2 * 1024 * 1024) throw new Error('Image must be 2 MB or smaller.');

            uploadedPath = `${crypto.randomUUID()}.${ext}`;
            
            const { error: uploadError } = await supabase.storage
                .from('medicine-images')
                .upload(uploadedPath, imageFile);

            if (uploadError) throw uploadError;

            imageUrl = supabase.storage.from('medicine-images').getPublicUrl(uploadedPath).data.publicUrl;
        }

        const finalData = { ...MedicineData, ...(imageUrl && { image_url: imageUrl }) };

        const { data, error } = await supabase.rpc('create_medicine_with_batch', {
            p_medicine: finalData
        });

        if (error) throw error;
        return { data, error: null };

    } catch (error) {
        if (uploadedPath) {
            await supabase.storage.from('medicine-images').remove([uploadedPath]);
        }
        console.error('Error in AddMedicine service:', error.message);
        return { data: null, error };
    }
}

export async function updateMedicine(medicineId, medicineData, imageFile = null) {
    let uploadedPath = null
    try {
        let payload = { ...medicineData }
        if (imageFile) {
            const ext = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' }[imageFile.type]
            if (!ext) throw new Error('Choose a JPG, PNG, or WebP image.')
            if (imageFile.size > 2 * 1024 * 1024) throw new Error('Image must be 2 MB or smaller.')

            uploadedPath = `${crypto.randomUUID()}.${ext}`
            const { error: uploadError } = await supabase.storage
                .from('medicine-images')
                .upload(uploadedPath, imageFile)
            if (uploadError) throw uploadError
            payload.image_url = supabase.storage.from('medicine-images').getPublicUrl(uploadedPath).data.publicUrl
        }

        const { data, error } = await supabase
            .from('medicines')
            .update(payload)
            .eq('id', medicineId)
            .select()
            .single()

        if (error) throw error
        return { data, error: null }
    } catch (error) {
        if (uploadedPath) {
            const { error: cleanupError } = await supabase.storage.from('medicine-images').remove([uploadedPath])
            if (cleanupError) console.error('Failed to remove an unlinked medicine image:', cleanupError.message)
        }
        console.error('Error in updateMedicine service:', error.message)
        return { data: null, error }
    }
}

export async function addMedicineStock(medicineId, quantity, stockDetails) {
    try {
        const { data, error } = await supabase.rpc('add_medicine_batch', {
            p_medicine_id: medicineId,
            p_quantity: quantity,
            p_batch_number: stockDetails?.batch_number ?? null,
            p_supplier: stockDetails?.supplier ?? null,
            p_manufacturing_date: stockDetails?.manufacturing_date ?? null,
            p_expiration_date: stockDetails?.expiration_date ?? null
        })

        if (error) throw error
        return { data, error: null }
    } catch (error) {
        console.error('Error in addMedicineStock service:', error.message)
        return { data: null, error }
    }
}

export async function disposeExpiredMedicineBatch(batchId, reason) {
    const trimmedReason = String(reason || '').trim()
    if (!trimmedReason) throw new Error('A disposal reason or remarks is required.')

    const { data, error } = await supabase.rpc('dispose_expired_medicine_batch', {
        p_batch_id: batchId,
        p_reason: trimmedReason
    })

    if (error) throw new Error(error.message)

    return data
}