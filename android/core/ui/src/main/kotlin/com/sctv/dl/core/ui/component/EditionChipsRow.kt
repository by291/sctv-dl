package com.sctv.dl.core.ui.component

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.BroadcastDate

/**
 * Shared multi-edition chip selector (`第 1 档`, `第 2 档`, ...) used identically by
 * `DateNavigatorBar` and `HistoricalCalendarSheet` when a single calendar date has multiple
 * broadcast editions.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun EditionChipsRow(
    editions: List<BroadcastDate>,
    activeDateId: String?,
    onSelectEdition: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (editions.size <= 1) {
        return
    }

    FlowRow(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        editions.forEachIndexed { index, edition ->
            val selected = edition.id == activeDateId
            FilterChip(
                selected = selected,
                onClick = { onSelectEdition(edition.id) },
                label = {
                    Text(
                        text = "第 ${index + 1} 档",
                        style = MaterialTheme.typography.labelMedium.copy(
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                        ),
                    )
                },
                colors = FilterChipDefaults.filterChipColors(
                    selectedContainerColor = MaterialTheme.colorScheme.primaryContainer,
                    selectedLabelColor = MaterialTheme.colorScheme.onPrimaryContainer,
                ),
            )
        }
    }
}
